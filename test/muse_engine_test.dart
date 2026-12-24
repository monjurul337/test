import 'dart:typed_data';

import 'package:ai_image_studio/cloudinary_api.dart';
import 'package:ai_image_studio/gemini_image_api.dart';
import 'package:image/image.dart' as img;
import 'package:ai_image_studio/muse_web.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Muse AI third engine', () {
    test('app never AI-upscales Muse results, regardless of dimensions', () {
      const creds = CloudinaryCredentials(cloudName: '', apiKey: '', apiSecret: '');
      final muse = MuseImageApi(creds);
      final gemini = GeminiImageApi(creds);
      for (final size in [(100, 100), (498, 885), (1024, 1024), (4096, 2160)]) {
        expect(muse.shouldAiUpscale(size.$1, size.$2), isFalse);
      }
      expect(muse.sharpenOnResize, isFalse);
      expect(muse.resizeCapturedImageDirectly, isTrue);
      expect(gemini.shouldAiUpscale(100, 100), isTrue);
      expect(gemini.sharpenOnResize, isTrue);
      expect(gemini.resizeCapturedImageDirectly, isFalse);
    });

    test('new and same-chat Muse prompts request Muse-side upscale', () {
      final initial = museDrawPrompt('a mountain', '9:16', 0);
      final reference = museDrawPrompt('edit [1]', '9:16', 1);
      final sameChat = museSameChatPrompt('edit [1]', '9:16');
      for (final p in [initial, reference, sameChat]) {
        expect(p, contains(museNativeResolutionInstruction));
        expect(p, contains('upscale it using your own capabilities'));
        expect(p, contains('as a JPG if supported'));
        expect(p.toLowerCase(), isNot(contains('do not upscale')));
      }
      expect(reference, contains('attached image 1'));
      expect(sameChat, contains('the first generated image in this chat'));
    });

    test('Muse-style resize uses plain cubic interpolation without sharpening', () {
      final source = img.Image(width: 8, height: 8);
      for (var y = 0; y < 8; y++) {
        for (var x = 0; x < 8; x++) {
          source.setPixelRgb(x, y, x * 30, y * 30, (x + y) * 15);
        }
      }
      final bytes = Uint8List.fromList(img.encodePng(source));
      final output = fitToAspect(bytes, '1:1', png: true, longSide: 32,
          sharpenOnEnlarge: false)!;
      final expected = img.copyResize(source, width: 32, height: 32,
          interpolation: img.Interpolation.cubic);
      expect([output.width, output.height], [32, 32]);
      expect(output.bytes, orderedEquals(img.encodePng(expected)));
    });

    test('engine kind persists by name', () {
      expect(ImageEngineKind.values.map((k) => k.name),
          containsAll(['cloudinary', 'gemini', 'muse']));
    });

    test('driver has resilient composer/send/image fallbacks', () {
      // Composer fallbacks.
      expect(museDriverJs, contains('textarea'));
      expect(museDriverJs, contains('contenteditable'));
      expect(museDriverJs, contains('role="textbox"'));
      // Send fallbacks.
      expect(museDriverJs, contains('aria-label*="send"'));
      expect(museDriverJs, contains("key: 'Enter'"));
      // Only the NEW large picture is taken.
      expect(museDriverJs, contains('dimsOk'));
      expect(museDriverJs, contains('closest'));
      expect(museDriverJs, contains('header, nav, aside, footer'));
      expect(museDriverJs, contains('before.has'));
      // Failures name their stage for a screenshot-able error.
      for (final stage in ['composer', 'send', 'wait']) {
        expect(museDriverJs, contains("'$stage'"));
      }
    });

    test('v1.30.8 audit: attach preview + upload settle, no dup prompt', () {
      expect(museDriverJs, contains('Reference image preview ashe ni'));
      expect(museDriverJs, contains('uploading|processing image'));
      expect(museDriverJs, contains('prompt.length * 1.5'));
      // Error phrases only after generation was actually seen, so a
      // prompt containing "quota" cannot false-fail the wait.
      expect(museDriverJs, contains('genSeen && now.length'));
    });

    test('status probe never asserts an email', () {
      expect(museStatusJs, contains('composer'));
      expect(museStatusJs.toLowerCase(), isNot(contains('email')));
    });

    test('draw prompt carries the originality / copyright check', () {
      final p = geminiDrawPrompt('a neon pine forest', '9:16', 0);
      expect(p, contains('ORIGINALITY:'));
      expect(p, contains('Google Lens'));
      expect(p, contains('fully original'));
      expect(p, contains('no copyrighted characters, logos,'));
      expect(p, contains('clearly different'));
      // Existing instructions stay untouched.
      expect(p, contains('QUALITY:'));
      expect(p, contains('FRAMING:'));
      expect(p, contains('AVOID:'));
    });

    test('no-session error tells the user where to sign in', () {
      const e = MuseWebException(
          'No Muse session: Settings-e giye Muse sign in koro.',
          expired: true);
      expect(e.expired, isTrue);
      expect(e.message, contains('Settings'));
    });

    test('session validity needs real cookie values', () {
      expect(museSessionLooksValid(''), isFalse);
      expect(museSessionLooksValid('null'), isFalse);
      expect(museSessionLooksValid('{"cookies":[]}'), isFalse);
      expect(
          museSessionLooksValid('{"cookies":[{"name":"a","value":""}]}'),
          isFalse);
      expect(
          museSessionLooksValid('{"cookies":[{"name":"a","value":"x"}]}'),
          isTrue);
      expect(museSessionLooksValid('not json'), isFalse);
    });

    test('stage errors are named, retry only pre-send stages', () {
      expect(museStageError('composer', 'x', login: true).expired, isTrue);
      expect(museStageError('composer', 'x', login: true).message,
          contains('Settings-e giye Muse sign in koro'));
      // No login evidence = slow net, never a false sign-in demand.
      expect(museStageError('composer', 'x').expired, isFalse);
      expect(museStageError('composer', 'x').message,
          contains('slow net'));
      expect(museStageError('download', 'HTTP 404').message,
          contains('(download)'));
      expect(museStageRetryable('composer'), isTrue);
      expect(museStageRetryable('attach'), isTrue);
      expect(museStageRetryable('send'), isTrue);
      expect(museStageRetryable('wait'), isFalse);
      expect(museStageRetryable('download'), isFalse);
    });

    test('image magic bytes reject HTML error pages', () {
      final jpg = [0xFF, 0xD8, ...List.filled(6000, 0)];
      final png = [0x89, 0x50, 0x4E, ...List.filled(6000, 0)];
      final html = '<html>error</html>'.codeUnits.followedBy(
          List.filled(6000, 32)).toList();
      expect(museBytesLookLikeImage(jpg), isTrue);
      expect(museBytesLookLikeImage(png), isTrue);
      expect(museBytesLookLikeImage(html), isFalse);
      expect(museBytesLookLikeImage([0xFF, 0xD8]), isFalse);
    });

    test('auth state: not-signed-in only on positive login evidence', () {
      expect(
          museAuthFromProbe(composer: true, login: false, signInButton: false),
          MuseAuthState.signedIn);
      expect(
          museAuthFromProbe(composer: false, login: true, signInButton: true),
          MuseAuthState.notSignedIn);
      expect(
          museAuthFromProbe(composer: false, login: false, signInButton: true),
          MuseAuthState.notSignedIn);
      // Slow/odd page: checking, never false not-signed-in.
      expect(
          museAuthFromProbe(
              composer: false, login: false, signInButton: false),
          MuseAuthState.checking);
      expect(museCookieCount('{"cookies":[{"name":"a","value":"x"},'
          '{"name":"b","value":""}]}'), 1);
      expect(museStatusJs, contains('90000'));
      expect(museDriverJs, contains('180000'));
    });

    test('driver snapshots after attach and verifies send/download', () {
      // Reference preview cannot be grabbed as the result.
      expect(museDriverJs, contains('Snapshot AFTER attaching'));
      expect(museDriverJs, contains('magicOk'));
      expect(museDriverJs, contains('stable[c.src]'));
      expect(museDriverJs, contains("fail('attach'"));
      expect(museStatusJs, contains('login'));
    });

    test('wait phase is re-askable with diagnostics, send verified', () {
      expect(museDriverJs, contains('museSnapshot'));
      expect(museDriverJs, contains('museSend'));
      expect(museDriverJs, contains('museWait'));
      expect(museDriverJs, contains('pending'));
      expect(museDriverJs, contains('diag'));
      expect(museDriverJs, contains('unsent'));
      expect(museDriverJs, contains('cleared-only'));
      expect(museDriverJs, contains('!e.contains(box)'));
      expect(museDriverJs, contains('backgroundImage'));
      expect(museDriverJs, contains("kind: 'canvas'"));
    });

    test('capture sees lazy/srcset imgs and can recover (v1.30.7)', () {
      // Image was generated on muse.ai but capture missed it:
      // srcset/data-src-only imgs, lazy force-load in 0x0 tab,
      // portrait thumbnails, several candidates tried.
      expect(museDriverJs, contains('data-src'));
      expect(museDriverJs, contains('srcsetUrls'));
      expect(museDriverJs, contains('forceLoad'));
      expect(museDriverJs, contains('shadowRoot'));
      expect(museDriverJs, contains('oldLazy'));
      expect(museDriverJs, contains('recover'));
      expect(museDriverJs, contains('rej='));
      // Snapshot must not poison placeholder-swap capture.
      expect(museDriverJs, contains('placeholder && lazy'));
    });

    test('one command = one new chat, verified empty (v1.30.9)', () {
      // Live report: generation in the open chat returned an OLD
      // image. Every command starts a new chat (button or root
      // navigation) and verifies empty before sending.
      expect(museDriverJs, contains('museNewChat'));
      expect(museDriverJs, contains('museChatState'));
      expect(museDriverJs, contains('new chat|new conversation'));
      expect(museDriverJs, contains('already-empty'));
      expect(museDriverJs, contains('navigate-root'));
      expect(museDriverJs, contains('msgs.length === 0'));
      expect(museStageRetryable('newchat'), isTrue);
      expect(museStageError('newchat', 'x').message,
          contains('(newchat)'));
      expect(museStageError('newchat', 'x').message,
          contains('New chat khola jay ni'));
    });
    test('capture only in-reply image, never page art (v1.30.10)', () {
      // Same brown bag returned twice: home suggestion art with a
      // changing signed URL defeated exact-URL snapshot diff and
      // was accepted before generation finished.
      expect(museDriverJs, contains('normUrl'));
      expect(museDriverJs, contains('inReply'));
      expect(museDriverJs, contains('DOCUMENT_POSITION_FOLLOWING'));
      expect(museDriverJs, contains('suspects'));
      expect(museDriverJs, contains('genSeenBefore'));
      expect(museDriverJs, contains('outsideReply'));
      expect(museDriverJs, contains('captured='));
    });
    test('v1.30.12 capture fix: proxy normUrl, CORS omit+remoteUrls, fast-finish', () {
      // Next.js /_next/image?url=... proxy URLs preserve inner identity.
      expect(museDriverJs, contains("searchParams.get('url')"));
      // CORS wildcard CDN fallback (omit) + native Dart remoteUrls fallback.
      expect(museDriverJs, contains("tryOnce('omit')"));
      expect(museDriverJs, contains('remoteUrls'));
      expect(museDriverJs, contains('dlErr='));
      // 2-tier reply capture (strict in-reply first, safe post-send fallback).
      expect(museDriverJs, contains('eligibleTier'));
      // v1.30.13: broader new-chat routes + whitespace-safe send verify.
      expect(museDriverJs, contains('home|app|create|studio'));
      expect(museDriverJs, contains('normS(boxText())'));
      // v1.30.15: reject 256x256 (17KB) UI icons & post-composer elements.
      expect(museDriverJs, contains('b.length > 25000'));
      expect(museDriverJs, contains('Math.max(w, h) >= 384'));
      expect(museDriverJs, contains('DOCUMENT_POSITION_PRECEDING'));
      expect(museDriverJs, contains('sizeRejected'));
      expect(museDriverJs, contains('if (a.contains(b)) return 1;'));
      expect(museDriverJs, contains('museDebugDump'));
      // v1.30.17 HAR proof: /thread/new is real new chat (never "/"), blob: priority.
      expect(museDriverJs, contains('/thread/new'));
      expect(museDriverJs, contains('isPrimaryRoot'));
      expect(museDriverJs, contains('thread-created'));
      expect(museDriverJs, contains('isBlob'));
      // v1.30.18 live debug-dump fix: headless 0x0 GeckoView More options -> Download
      // full-res fs.raw blob capture + space-icon chrome exclusion.
      expect(museDriverJs, contains('triggerMuseDownload'));
      expect(museDriverJs, contains('__aisBlobs'));
      expect(museDriverJs, contains('hatch-nav-artifact'));
      expect(museDriverJs, contains('more-download-raw'));
      // v1.30.19: Radix pointerdown menu opener + compact WebP (>10KB) support.
      expect(museDriverJs, contains('pointerdown'));
      expect(museDriverJs, contains('isWebp'));
      expect(museDriverJs, contains('octet-stream'));
      // v1.30.20: NEVER capture startup mascot blobs; snapshot beforeClickSet
      // right before clicking Download and iterate all post-prompt More options.
      expect(museDriverJs, contains('beforeClickSet'));
      expect(museDriverJs, contains('findAssistantMoreBtns'));
      // v1.30.21: 60s URL.revokeObjectURL deferral + single-gesture pointerTap.
      expect(museDriverJs, contains('revokeObjectURL'));
      expect(museDriverJs, contains('pointerTap'));
    });
  });
}
// v1.30.8 Muse-only audit regressions are asserted in the group above
// via driver-source checks; see MUSE_AUDIT_FIX.md.
