import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'android_gecko.dart';
import 'browser/chromium_browser.dart';
import 'browser/image_prompt_service.dart';
import 'secure_store.dart';

/// Muse AI (muse.ai) web-session image generation - the third
/// image engine, built exactly like the Gemini one: NO API key. The
/// user signs in himself once in the app's own browser profile
/// (Settings > Muse web session); generation then runs inside that
/// signed-in muse.ai page: the driver types the prompt into the
/// composer, sends it, waits for the generated picture and downloads
/// it. Nothing is copied out and no password is ever asked or stored.
///
/// Honest limit: the muse.ai page structure was NOT live-tested when
/// this was built (no signed-in session was available to the builder),
/// so the driver uses resilient selectors with several fallbacks and
/// every failure names the exact stage that broke, so a screenshot of
/// the error is enough to fix it.
class MuseWebException implements Exception {
  const MuseWebException(this.message, {this.expired = false});
  final String message;

  /// True when the fix is signing in again in Settings.
  final bool expired;

  @override
  String toString() => message;
}

const museHomeUrl = 'https://muse.ai/';

/// True when a saved Muse session JSON actually holds cookies with
/// values (an empty/analytics-only blob must not read "Signed in").
bool museSessionLooksValid(String json) {
  try {
    final v = jsonDecode(json);
    if (v is! Map) return false;
    final cookies = v['cookies'];
    if (cookies is! List || cookies.isEmpty) return false;
    return cookies.any((c) =>
        c is Map && (c['value'] ?? '').toString().trim().isNotEmpty);
  } catch (_) {
    return false;
  }
}

/// Single source of truth for Muse signed-in state. The Settings
/// pill, Test and generation all read this - they can never disagree
/// again (v1.30.3 pill said Signed in from any saved cookie while
/// Test said Not signed in from a 15s probe on a 12 KB/s net).
enum MuseAuthState { signedIn, sessionSaved, checking, notSignedIn }

/// Number of saved Muse cookies with values (diagnostic only -
/// never names/values/emails).
int museCookieCount(String json) {
  try {
    final v = jsonDecode(json);
    if (v is! Map) return 0;
    final cookies = v['cookies'];
    if (cookies is! List) return 0;
    return cookies
        .where((c) =>
            c is Map && (c['value'] ?? '').toString().trim().isNotEmpty)
        .length;
  } catch (_) {
    return 0;
  }
}

/// Maps one status-probe answer to an auth state. Not-signed-in is
/// declared ONLY on positive login evidence (login page / password
/// field / sign-in button with no composer); a probe that simply
/// could not confirm (slow load, odd DOM) is [MuseAuthState.checking],
/// never a false "Not signed in".
MuseAuthState museAuthFromProbe({
  required bool composer,
  required bool login,
  required bool signInButton,
}) {
  if (composer && !login) return MuseAuthState.signedIn;
  if (login || (signInButton && !composer)) {
    return MuseAuthState.notSignedIn;
  }
  return MuseAuthState.checking;
}

/// Bangla-friendly, stage-named error for the user (screenshot-able).
({String message, bool expired}) museStageError(String stage, String err,
    {bool login = false}) {
  final where = switch (stage) {
    'composer' => login
        ? 'Muse sign-in pawa jay ni'
        : 'Muse page load hoy ni (slow net hote pare)',
    'attach' => 'Reference image attach hoy ni',
    'send' => 'Prompt pathano jay ni',
    'wait' => 'Image ashe ni',
    'download' => 'Image download hoy ni',
    _ => 'Muse driver-e problem',
  };
  return (
    message: 'Muse generation failed ($stage): $where. $err'
        '${stage == 'composer' && login ? ' Settings-e giye Muse sign in koro.' : ''}'
        '${stage == 'composer' && !login ? ' Net slow hole abar try koro.' : ''}',
    expired: stage == 'composer' && login,
  );
}

/// Stages where nothing was sent to Muse yet, so one automatic retry
/// cannot burn quota or double-generate.
bool museStageRetryable(String stage) =>
    stage == 'composer' || stage == 'attach' || stage == 'send';

/// Magic-byte check so an HTML error page can never pass as an image.
bool museBytesLookLikeImage(List<int> b) =>
    b.length > 5000 &&
    ((b[0] == 0xFF && b[1] == 0xD8) ||
        (b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E) ||
        (b[0] == 0x52 && b[1] == 0x49 && b[8] == 0x57) ||
        (b[0] == 0x47 && b[1] == 0x49 && b[2] == 0x46));


/// In-page driver shared by the desktop (CDP evaluate) and Android
/// (GeckoView content script, android_native/assets/ais_cookies/
/// muse_bridge.js - keep the two copies in sync). Called as
/// `museDrive(prompt, refsBase64Array, timeoutMs)` and answers a JSON
/// string: {ok:true, x:"<base64 image>"} or
/// {ok:false, stage:"composer|send|wait|download", e:"..."}.
const museDriverJs = r'''
async function museDrive(prompt, refs, timeoutMs) {
  const sleep = (ms) => new Promise(r => setTimeout(r, ms));
  const fail = (stage, e) => JSON.stringify({ok:false, stage:stage, e:String(e), url:location.href});
  const visible = (e) => {
    if (!e) return false;
    const cs = getComputedStyle(e);
    if (cs.display === 'none' || cs.visibility === 'hidden' ||
      parseFloat(cs.opacity || '1') <= 0.05) return false;
    const r = e.getBoundingClientRect();
    // Hidden GeckoView tab: viewport/layout can be degenerate
    // (innerWidth 0 or zero rects) even on a healthy signed-in page.
    // Trust computed style then; only enforce size on a sane layout.
    if (innerWidth < 50 || innerHeight < 50) return true;
    return r.width >= 8 && r.height >= 8;
  };
  const loginPage = () =>
    /\/(login|signin|sign-in|auth)(\/|\?|#|$)/i.test(location.pathname) ||
    !!document.querySelector('input[type="password"]');
  try {
    // ---- find the composer (scored fallbacks, slow-net patient) ----
    const findBox = () => {
      const cand = [...document.querySelectorAll(
        'textarea, [contenteditable]:not([contenteditable="false"]), ' +
        '[role="textbox"], [data-testid*="composer" i], ' +
        '[data-testid*="message-input" i]')]
        .filter(e => visible(e) && !e.disabled && !e.readOnly &&
          e.getAttribute('aria-disabled') !== 'true');
      let best = null, bestScore = -1;
      for (const e of cand) {
        const hint = ((e.getAttribute('placeholder') || '') + ' ' +
          (e.getAttribute('data-placeholder') || '') + ' ' +
          (e.getAttribute('aria-label') || '')).toLowerCase();
        if (/search|email|password|name|title/.test(hint)) continue;
        let s = 0;
        if (/message|ask|chat|prompt|describe|type/.test(hint)) s += 4;
        if (e.tagName === 'TEXTAREA') s += 2;
        if (e.isContentEditable) s += 2;
        const r = e.getBoundingClientRect();
        if (r.width >= 200) s += 2;
        if (r.bottom > innerHeight * 0.45) s += 2; // composer sits low
        if (s > bestScore) { bestScore = s; best = e; }
      }
      return best;
    };
    let box = null;
    const boxUntil = Date.now() + 180000;
    while (!box && Date.now() < boxUntil) {
      box = findBox();
      if (!box) {
        if (loginPage() && Date.now() > boxUntil - 150000) break;
        await sleep(500);
      }
    }
    if (!box) {
      const r = JSON.parse(fail('composer', loginPage()
        ? 'Muse is showing the sign-in page - session expired or not signed in.'
        : 'No message box found on muse.ai after 3 minutes (slow net?).'));
      r.login = loginPage();
      return JSON.stringify(r);
    }
    const imgSrc = (i) => i.currentSrc || i.src || '';
    const snapshot = () => new Set([...document.images].map(imgSrc));
    // ---- attach reference images (fail loudly, never silently skip) ----
    if (refs && refs.length) {
      let input = document.querySelector(
        'input[type="file"][accept*="image"], input[type="file"]');
      if (!input) {
        const btn = [...document.querySelectorAll('button, [role="button"]')]
          .find(e => visible(e) && /attach|upload|add (image|photo|file)/i
            .test(e.getAttribute('aria-label') || e.title || ''));
        if (btn) {
          btn.click();
          const t = Date.now() + 4000;
          while (!input && Date.now() < t) {
            await sleep(300);
            input = document.querySelector(
              'input[type="file"][accept*="image"], input[type="file"]');
          }
        }
      }
      if (!input) return fail('attach',
        'Reference image could not be attached (no upload control found).');
      const preBefore = snapshot();
      try {
        const dt = new DataTransfer();
        refs.forEach((b64, i) => {
          const bin = atob(b64); const u8 = new Uint8Array(bin.length);
          for (let j = 0; j < bin.length; j++) u8[j] = bin.charCodeAt(j);
          dt.items.add(new File([u8], 'ref' + (i + 1) + '.jpg',
            {type: 'image/jpeg'}));
        });
        input.files = dt.files;
        input.dispatchEvent(new Event('input', {bubbles: true}));
        input.dispatchEvent(new Event('change', {bubbles: true}));
      } catch (e) {
        return fail('attach', 'Reference attach failed: ' + e);
      }
      // Wait for the upload preview / settle (slow net uploads).
      const t = Date.now() + 12000;
      while (Date.now() < t) {
        const fresh = [...document.images].some(i =>
          imgSrc(i) && !preBefore.has(imgSrc(i)));
        if (fresh) break;
        await sleep(400);
      }
      await sleep(800);
    }
    // Snapshot AFTER attaching: the reference preview must never be
    // mistaken for the generated picture.
    const before = snapshot();
    const beforeText = document.body ? document.body.innerText || '' : '';
    // ---- type the prompt, verify it landed ----
    const boxText = () =>
      (box.value !== undefined ? box.value : box.innerText || '');
    const typeOnce = () => {
      box.focus();
      if (box.tagName === 'TEXTAREA' || box.tagName === 'INPUT') {
        const proto = box.tagName === 'TEXTAREA'
          ? HTMLTextAreaElement.prototype : HTMLInputElement.prototype;
        const setter = Object.getOwnPropertyDescriptor(proto, 'value').set;
        setter.call(box, '');
        box.dispatchEvent(new InputEvent('input',
          {bubbles: true, inputType: 'deleteContentBackward'}));
        setter.call(box, prompt);
        box.dispatchEvent(new InputEvent('input',
          {bubbles: true, inputType: 'insertText', data: prompt}));
        box.dispatchEvent(new Event('change', {bubbles: true}));
      } else {
        const sel = getSelection();
        sel.selectAllChildren(box);
        if (!document.execCommand('insertText', false, prompt)) {
          box.textContent = prompt;
        }
        box.dispatchEvent(new InputEvent('input',
          {bubbles: true, inputType: 'insertText', data: prompt}));
      }
    };
    typeOnce();
    await sleep(400);
    if (!boxText().includes(prompt.slice(0, 40))) {
      typeOnce();
      await sleep(600);
    }
    if (!boxText().includes(prompt.slice(0, 40))) return fail('send',
      'The prompt could not be typed into the Muse message box.');
    // ---- send, verifying it actually went (no double-send) ----
    const promptHead = prompt.slice(0, 40);
    const sentOk = () => {
      if (!boxText().includes(promptHead)) return true; // composer cleared
      const stop = [...document.querySelectorAll('button, [role="button"]')]
        .some(e => visible(e) && /stop|cancel generation/i
          .test(e.getAttribute('aria-label') || ''));
      if (stop) return true; // generation started
      // A user bubble echoing the prompt outside the composer.
      return [...document.querySelectorAll('div, p, span')].some(e =>
        e !== box && !box.contains(e) && visible(e) &&
        (e.innerText || '').includes(promptHead) &&
        e.children.length < 6);
    };
    const waitSent = async (ms) => {
      const t = Date.now() + ms;
      while (Date.now() < t) {
        if (sentOk()) return true;
        await sleep(400);
      }
      return sentOk();
    };
    const sendSels = [
      'button[aria-label*="send" i]', 'button[aria-label*="submit" i]',
      '[role="button"][aria-label*="send" i]', 'button[type="submit"]'
    ];
    let clicked = false;
    const btnUntil = Date.now() + 6000;
    while (!clicked && Date.now() < btnUntil) {
      for (const s of sendSels) {
        const b = [...document.querySelectorAll(s)].filter(e =>
          visible(e) && !e.disabled &&
          e.getAttribute('aria-disabled') !== 'true');
        if (b.length) { b[b.length - 1].click(); clicked = true; break; }
      }
      if (!clicked) await sleep(400);
    }
    let sent = clicked && await waitSent(6000);
    if (!sent && boxText().includes(promptHead)) {
      for (const mods of [{}, {ctrlKey: true}, {metaKey: true}]) {
        box.focus();
        for (const type of ['keydown', 'keypress', 'keyup']) {
          box.dispatchEvent(new KeyboardEvent(type, Object.assign(
            {key: 'Enter', code: 'Enter', keyCode: 13, which: 13,
             bubbles: true, cancelable: true}, mods)));
        }
        if (await waitSent(4000)) { sent = true; break; }
        if (!boxText().includes(promptHead)) { sent = true; break; }
      }
    }
    if (!sent) return fail('send',
      'The prompt was typed but could not be sent (no working send button / Enter).');
    // ---- wait for the NEW generated picture (stable, real size) ----
    const deadline = Date.now() + (timeoutMs || 240000);
    const badAlt = /avatar|profile|icon|logo|emoji|favicon/i;
    const candidates = () => {
      const out = [];
      for (const i of document.images) {
        const src = imgSrc(i);
        if (!src || before.has(src)) continue;
        if (src.startsWith('data:image/svg')) continue;
        if (!i.complete || i.naturalWidth < 256 || i.naturalHeight < 256)
          continue;
        const r = i.getBoundingClientRect();
        if (innerWidth >= 50 && (r.width < 160 || r.height < 160))
          continue; // thumbs/avatars (skip check on degenerate layout)
        if (badAlt.test((i.alt || '') + ' ' + (i.className || ''))) continue;
        if (i.closest('header, nav, aside, footer')) continue;
        out.push({el: i, src: src,
          area: i.naturalWidth * i.naturalHeight});
      }
      return out.sort((a, b) => b.area - a.area);
    };
    const errPhrases = [
      'limit reached', 'rate limit', 'too many requests',
      'try again later', 'something went wrong',
      'unable to generate', 'cannot generate', "can't generate",
      'content policy', 'quota'
    ];
    let img = null, stableSrc = '', stableCount = 0;
    while (Date.now() < deadline) {
      const cand = candidates();
      if (cand.length) {
        const top = cand[0];
        if (top.src === stableSrc) {
          if (++stableCount >= 2) { img = top.el; break; }
        } else { stableSrc = top.src; stableCount = 0; }
      } else {
        stableSrc = ''; stableCount = 0;
        // Fail fast on a NEW error/limit message instead of waiting
        // the whole timeout on slow net.
        const now = document.body ? document.body.innerText || '' : '';
        if (now.length > beforeText.length) {
          const fresh = now.toLowerCase();
          const hit = errPhrases.find(p =>
            fresh.includes(p) && !beforeText.toLowerCase().includes(p));
          if (hit) return fail('wait',
            'Muse replied with an error/limit message ("' + hit +
            '"). Wait a bit or check the account, then try again.');
        }
      }
      await sleep(700);
    }
    if (!img) return fail('wait',
      'No generated image appeared on muse.ai within the time limit. ' +
      'The reply may be text-only, still generating, or the account limit is reached.');
    // ---- download with the page session, verified image bytes ----
    const magicOk = (b) => b.length > 5000 && (
      (b[0] === 0xFF && b[1] === 0xD8) ||                       // JPEG
      (b[0] === 0x89 && b[1] === 0x50 && b[2] === 0x4E) ||     // PNG
      (b[0] === 0x52 && b[1] === 0x49 && b[8] === 0x57) ||     // WebP
      (b[0] === 0x47 && b[1] === 0x49 && b[2] === 0x46));      // GIF
    const urls = [];
    const srcset = (img.getAttribute('srcset') || '').split(',')
      .map(s => s.trim().split(/\s+/)).filter(p => p[0])
      .sort((a, b) => (parseInt(b[1]) || 0) - (parseInt(a[1]) || 0));
    if (srcset.length) urls.push(srcset[0][0]);
    for (const u of [img.currentSrc, img.src]) {
      if (u && !urls.includes(u)) urls.push(u);
    }
    let buf = null, lastErr = '';
    for (const u of urls) {
      for (let attempt = 0; attempt < 3 && !buf; attempt++) {
        try {
          const r = await fetch(u, {credentials: 'include'});
          if (!r.ok) { lastErr = 'HTTP ' + r.status; }
          else {
            const b = new Uint8Array(await r.arrayBuffer());
            if (magicOk(b)) buf = b;
            else lastErr = 'not an image (' + b.length + ' bytes)';
          }
        } catch (e) { lastErr = String(e); }
        if (!buf && attempt < 2) await sleep(1200 * (attempt + 1));
      }
      if (buf) break;
    }
    if (!buf) {
      // Canvas fallback: the picture is already loaded in the page.
      try {
        const c = document.createElement('canvas');
        c.width = img.naturalWidth; c.height = img.naturalHeight;
        c.getContext('2d').drawImage(img, 0, 0);
        const blob = await new Promise(res =>
          c.toBlob(res, 'image/jpeg', 0.95));
        if (blob) {
          const b = new Uint8Array(await blob.arrayBuffer());
          if (magicOk(b)) buf = b;
        }
      } catch (e) { lastErr = String(e); }
    }
    if (!buf) return fail('download',
      'Image download failed (' + lastErr + ').');
    // Very large files: re-encode in-page (max 2560px, q92) so the
    // bridge/native message stays small and fast on slow net. The
    // upscale pipeline still receives plenty of resolution.
    if (buf.length > 3500000) {
      try {
        const bmp = await createImageBitmap(new Blob([buf]));
        const scale = Math.min(1, 2560 / Math.max(bmp.width, bmp.height));
        if (scale < 1) {
          const c = document.createElement('canvas');
          c.width = Math.round(bmp.width * scale);
          c.height = Math.round(bmp.height * scale);
          c.getContext('2d').drawImage(bmp, 0, 0, c.width, c.height);
          const blob = await new Promise(res =>
            c.toBlob(res, 'image/jpeg', 0.92));
          if (blob && blob.size > 5000 && blob.size < buf.length) {
            buf = new Uint8Array(await blob.arrayBuffer());
          }
        }
      } catch (e) { /* keep original bytes */ }
    }
    let bin = '';
    for (let i = 0; i < buf.length; i += 32768) {
      bin += String.fromCharCode.apply(null, buf.subarray(i, i + 32768));
    }
    return JSON.stringify({ok: true, x: btoa(bin), url: location.href});
  } catch (e) {
    return fail('driver', e);
  }
}
''';

/// Status probe: signed in (composer present) or not. Answers JSON
/// {composer:bool, url:"..."}.
const museStatusJs = r'''
(async () => {
  const sleep = (ms) => new Promise(r => setTimeout(r, ms));
  const visible = (e) => {
    const cs = getComputedStyle(e);
    if (cs.display === 'none' || cs.visibility === 'hidden') return false;
    if (innerWidth < 50 || innerHeight < 50) return true;
    const r = e.getBoundingClientRect();
    return r.width >= 8 && r.height >= 8;
  };
  const composerEl = () => [...document.querySelectorAll(
    'textarea, [contenteditable]:not([contenteditable="false"]), ' +
    '[role="textbox"], [data-testid*="composer" i], ' +
    '[data-testid*="message-input" i]')]
    .find(e => visible(e) && !e.disabled && !e.readOnly &&
      !/search|password/.test(((e.getAttribute('placeholder') || '') +
        ' ' + (e.getAttribute('aria-label') || '')).toLowerCase()));
  const loginEvidence = () =>
    /\/(login|signin|sign-in|auth)(\/|\?|#|$)/i.test(location.pathname) ||
    [...document.querySelectorAll('input[type="password"]')]
      .some(e => visible(e));
  const signInBtn = () =>
    [...document.querySelectorAll('button, a, [role="button"]')]
      .some(e => visible(e) &&
        /^(sign in|log in|login)$/i.test((e.innerText || '').trim()));
  // 90s: his net can be ~12 KB/s - the old 15s probe declared
  // "Not signed in" while the signed-in page was still loading.
  const until = Date.now() + 90000;
  while (true) {
    const box = composerEl();
    const login = loginEvidence();
    const btn = signInBtn();
    const diag = {
      composer: !!box,
      composerTag: box ? box.tagName.toLowerCase() : '',
      login: login,
      signInButton: btn,
      ready: document.readyState,
      path: location.pathname,
      bodyChars: document.body ? (document.body.innerText || '').length : 0,
      vw: innerWidth, vh: innerHeight,
      url: location.href,
    };
    if (box && !login) return JSON.stringify(diag);
    if (login && Date.now() > until - 60000) return JSON.stringify(diag);
    if (Date.now() >= until) return JSON.stringify(diag);
    await sleep(700);
  }
})()
''';

class MuseSessionManager {
  MuseSessionManager._();

  static bool get browserSupported =>
      Platform.isWindows ||
      Platform.isLinux ||
      Platform.isMacOS ||
      AndroidGecko.supported;

  /// True when a Muse session was saved on this device.
  static Future<bool> hasSavedSession() async =>
      museSessionLooksValid(await MuseWebStore.load());

  /// One-time sign-in in the app's own browser profile. The user signs
  /// in himself on muse.ai; afterwards the session cookies are saved
  /// (status only - no email is read or shown). Returns true when a
  /// session was captured.
  static Future<bool> signInWithBrowser() async {
    if (AndroidGecko.supported) {
      final cookies = await AndroidGecko.museSignIn();
      if (cookies.isEmpty) return false;
      await MuseWebStore.save(jsonEncode({'cookies': cookies}));
      return true;
    }
    if (!ChromiumBrowser.supported) {
      throw const MuseWebException(
          'Muse sign-in needs the desktop (Windows) or Android build.');
    }
    final svc = ImagePromptService.instance;
    await svc.closeBrowserForSignIn();
    // Normal browser window on muse.ai; the user signs in and closes
    // the window, then the cookies are read from the profile.
    await ChromiumBrowser.launchPlain(
      preferredExecutable: svc.browserPath,
      url: museHomeUrl,
      autoClose: false,
    );
    await Future.delayed(const Duration(milliseconds: 600));
    return refreshFromBrowser();
  }

  /// Re-reads the muse.ai cookies from the signed-in browser profile
  /// and saves them. False when the profile is not signed in.
  static Future<bool> refreshFromBrowser() async {
    List<Map<String, dynamic>> cookies;
    if (AndroidGecko.supported) {
      cookies = await AndroidGecko.museCookies();
    } else if (ChromiumBrowser.supported) {
      final b = await ChromiumBrowser.backgroundBrowser(
          preferredExecutable: ImagePromptService.instance.browserPath);
      if (b == null) return false;
      cookies = await b.museCookies();
    } else {
      return false;
    }
    if (cookies.isEmpty) return false;
    await MuseWebStore.save(jsonEncode({'cookies': cookies}));
    return true;
  }

  /// Opens muse.ai in the signed-in profile and checks the composer
  /// is there. Slow-net proof: up to 3 probe attempts (90s in-page
  /// each, tab reset between), progress lines while waiting, and
  /// "Not signed in" ONLY on positive login evidence. Returns the
  /// shared [MuseAuthState] plus diagnostic lines (stage, cookie
  /// count, tab/probe result - never cookie values or emails).
  static Future<
      ({
        bool ok,
        MuseAuthState state,
        String message,
        List<String> lines
      })> test({void Function(String line)? onProgress}) async {
    final cookies = museCookieCount(await MuseWebStore.load());
    final lines = <String>['Saved Muse cookies: $cookies'];
    MuseAuthState state = cookies > 0
        ? MuseAuthState.sessionSaved
        : MuseAuthState.notSignedIn;
    for (var attempt = 1; attempt <= 3; attempt++) {
      onProgress?.call(
          'Muse check $attempt/3: page load hocche (slow net hole '
          '2-3 minute lagte pare)...');
      try {
        final r = await _eval(museStatusJs,
            timeout: const Duration(seconds: 150));
        final j = jsonDecode(r) as Map<String, dynamic>;
        state = museAuthFromProbe(
          composer: j['composer'] == true,
          login: j['login'] == true,
          signInButton: j['signInButton'] == true,
        );
        lines.add('Probe $attempt: tab connected, path=${j['path']}, '
            'ready=${j['ready']}, composer=${j['composer']} '
            '(${j['composerTag']}), login=${j['login']}, '
            'signInBtn=${j['signInButton']}, page=${j['bodyChars']} chars, '
            'view=${j['vw']}x${j['vh']}');
        if (state != MuseAuthState.checking) break;
      } catch (e) {
        lines.add('Probe $attempt: tab answer pay ni ($e)');
        state = MuseAuthState.checking;
      }
      if (attempt < 3) {
        onProgress?.call('Abar check kori (fresh tab)...');
        await resetTab();
        await Future.delayed(const Duration(seconds: 3));
      }
    }
    final message = switch (state) {
      MuseAuthState.signedIn => 'Muse: Signed in (composer found). '
          'Generate korte paro.',
      MuseAuthState.notSignedIn =>
        'Muse: Not signed in - Settings-e giye Muse sign in koro.',
      _ => 'Muse: Session saved ache, kintu slow net-er jonno page '
          'confirm kora jay ni. Net ektu valo hole Test abar dao, '
          'na hole generate try koro.',
    };
    return (
      ok: state == MuseAuthState.signedIn,
      state: state,
      message: message,
      lines: [message, ...lines],
    );
  }

  /// Drops the hidden muse.ai tab so the next probe/generation
  /// opens a fresh one in the signed-in profile.
  static Future<void> resetTab() async {
    if (AndroidGecko.supported) {
      await AndroidGecko.museResetTab().catchError((_) {});
    }
  }

  /// Generates one image through the signed-in muse.ai page and
  /// returns its raw bytes. [refs] are reference image bytes.
  static Future<Uint8List> generateImage(
    String prompt, {
    List<Uint8List> refs = const [],
    Duration timeout = const Duration(minutes: 10),
  }) async {
    if (!await hasSavedSession()) {
      // Maybe signed in in the profile but never saved: try once,
      // unless the user explicitly Removed the session (then the
      // engine must stay off until they sign in again).
      final got = await MuseWebStore.wasRemoved()
          ? false
          : await refreshFromBrowser().catchError((_) => false);
      if (!got) {
        throw const MuseWebException(
            'No Muse session: Settings-e giye Muse sign in koro.',
            expired: true);
      }
    }
    final waitMs = timeout.inMilliseconds - 20000;
    final args = jsonEncode([
      prompt,
      [for (final r in refs) base64Encode(r)],
      waitMs < 30000 ? 30000 : waitMs,
    ]);
    // One automatic retry ONLY for stages before anything was sent
    // (composer/attach/send): a stale hidden tab or slow page then
    // recovers by itself, with zero quota risk. Wait/download
    // failures are never retried - the image may already exist.
    for (var attempt = 0; attempt < 2; attempt++) {
      final raw = await _eval('$museDriverJs\nmuseDrive(...$args)',
          timeout: timeout);
      final j = jsonDecode(raw) as Map<String, dynamic>;
      if (j['ok'] == true && j['x'] is String) {
        final bytes = base64Decode(j['x'] as String);
        if (!museBytesLookLikeImage(bytes)) {
          throw const MuseWebException(
              'Muse generation failed (download): Image download hoy ni. '
              'The downloaded file was not a real image.');
        }
        return bytes;
      }
      final stage = (j['stage'] ?? 'driver').toString();
      final err = (j['e'] ?? 'unknown error').toString();
      if (attempt == 0 && museStageRetryable(stage)) {
        await resetTab();
        await refreshFromBrowser().catchError((_) => false);
        await Future.delayed(const Duration(seconds: 2));
        continue;
      }
      final mapped =
          museStageError(stage, err, login: j['login'] == true);
      throw MuseWebException(mapped.message, expired: mapped.expired);
    }
    throw const MuseWebException('Muse generation failed (driver).');
  }

  /// Runs [js] inside a muse.ai tab of the signed-in profile
  /// (Android: GeckoView content script; desktop: CDP evaluate).
  static Future<String> _eval(String js, {required Duration timeout}) async {
    if (AndroidGecko.supported) {
      final r = await AndroidGecko.museEval(js, timeout: timeout);
      if (r == null || r.trim().isEmpty) {
        throw const MuseWebException(
            'The built-in browser did not answer the Muse request. '
            'Settings-e giye Muse sign in kore abar try koro.',
            expired: true);
      }
      return r;
    }
    if (ChromiumBrowser.supported) {
      final b = await ChromiumBrowser.backgroundBrowser(
          preferredExecutable: ImagePromptService.instance.browserPath);
      if (b == null) {
        throw const MuseWebException(
            'Could not open the app browser profile. Close any open '
            'browser window of the app and try again.');
      }
      return b.museEval(js, timeout: timeout);
    }
    throw const MuseWebException(
        'Muse engine needs the desktop (Windows) or Android build.');
  }
}
