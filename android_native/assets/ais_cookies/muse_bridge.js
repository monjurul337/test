// Muse AI page bridge of the Android built-in browser (GeckoView).
// Runs at document_start on muse.ai pages only - the Android twin
// of the desktop CDP driver. Hooks URL.createObjectURL, URL.revokeObjectURL
// (defers revoke 60s so immediate post-download revoke never breaks fetch),
// and <a download> clicks via Firefox wrappedJSObject + exportFunction.
(() => {
  if (window.top !== window.self) return;
  window.__aisBlobs = window.__aisBlobs || [];
  window.__aisDownloadBlob = "";
  window.__aisCaptureDownload = false;
  window.__aisMuseHookOk = false;
  window.__aisIoHookOk = false;
  const keepUrls = new Set();

  try {
    const pageWin = window.wrappedJSObject;
    if (pageWin && typeof exportFunction === "function" && !pageWin.__aisMuseHooked) {
      pageWin.__aisMuseHooked = true;
      const origCreate = pageWin.URL && pageWin.URL.createObjectURL;
      if (typeof origCreate === "function") {
        const hookedCreate = function (obj) {
          const u = origCreate.call(pageWin.URL, obj);
          try {
            const sz = obj && typeof obj.size === "number" ? obj.size : 0;
            const tp = obj && obj.type ? String(obj.type) : "";
            if (typeof u === "string" && u.startsWith("blob:") && sz > 10000 &&
                (!tp || /^image\//i.test(tp) || /octet-stream/i.test(tp))) {
              keepUrls.add(u);
              window.__aisBlobs.push({ url: u, size: sz, type: tp, t: Date.now() });
              if (window.__aisBlobs.length > 40) window.__aisBlobs.shift();
            }
          } catch (e) {}
          return u;
        };
        pageWin.URL.createObjectURL = exportFunction(hookedCreate, pageWin.URL);
        window.__aisMuseHookOk = true;
      }
      const origRevoke = pageWin.URL && pageWin.URL.revokeObjectURL;
      if (typeof origRevoke === "function") {
        const hookedRevoke = function (u) {
          const su = String(u || "");
          if (keepUrls.has(su)) {
            setTimeout(() => {
              keepUrls.delete(su);
              try { origRevoke.call(pageWin.URL, su); } catch (e) {}
            }, 60000);
            return;
          }
          return origRevoke.call(pageWin.URL, u);
        };
        pageWin.URL.revokeObjectURL = exportFunction(hookedRevoke, pageWin.URL);
      }
      const aProto = pageWin.HTMLAnchorElement && pageWin.HTMLAnchorElement.prototype;
      const origClick = aProto && aProto.click;
      if (typeof origClick === "function") {
        const hookedClick = function () {
          try {
            const href = String(this.href || (this.getAttribute && this.getAttribute("href")) || "");
            if (window.__aisCaptureDownload && href.startsWith("blob:")) {
              keepUrls.add(href);
              window.__aisDownloadBlob = href;
              return;
            }
          } catch (e) {}
          return origClick.apply(this, arguments);
        };
        aProto.click = exportFunction(hookedClick, aProto);
      }
      // Headless 0x0 GeckoSession fix (v1.30.24): Muse lazy-loads generated
      // images via IntersectionObserver. In an unattached 0x0 GeckoSession,
      // elements never intersect the 0x0 viewport so Muse never requests
      // fs.thumbnail / URL.createObjectURL. Use pageWin.Proxy + Reflect.construct
      // so `new IntersectionObserver(...)` stays a real constructor in Firefox
      // GeckoView and `instanceof IntersectionObserver` remains true.
      const OrigIO = pageWin.IntersectionObserver;
      if (typeof OrigIO === "function" && typeof pageWin.Proxy === "function" &&
          pageWin.Reflect && typeof pageWin.Reflect.construct === "function") {
        const handler = new pageWin.Object();
        handler.construct = exportFunction(function (target, args, newTarget) {
          const cb = args && args[0];
          const inner = pageWin.Reflect.construct(target, args, newTarget);
          try {
            const observed = new Set();
            const origObserve = inner.observe.bind(inner);
            const origUnobserve = inner.unobserve.bind(inner);
            const origDisconnect = inner.disconnect.bind(inner);
            const fire = (el) => {
              try {
                if (!observed.has(el) || typeof cb !== "function") return;
                if (pageWin.innerWidth >= 50 && pageWin.innerHeight >= 50) return;
                const arr = new pageWin.Array();
                const entry = new pageWin.Object();
                entry.target = el;
                entry.isIntersecting = true;
                entry.intersectionRatio = 1;
                entry.time = Date.now();
                const rect = new pageWin.Object();
                rect.x = 0; rect.y = 0; rect.width = 400; rect.height = 400;
                rect.top = 0; rect.left = 0; rect.bottom = 400; rect.right = 400;
                entry.boundingClientRect = rect;
                entry.intersectionRect = rect;
                entry.rootBounds = rect;
                arr.push(entry);
                cb.call(inner, arr, inner);
              } catch (e) {}
            };
            inner.observe = exportFunction(function (el) {
              observed.add(el);
              try { origObserve(el); } catch (e) {}
              if (pageWin.innerWidth < 50 || pageWin.innerHeight < 50) {
                setTimeout(() => fire(el), 30);
                setTimeout(() => fire(el), 250);
              }
            }, inner);
            inner.unobserve = exportFunction(function (el) {
              observed.delete(el);
              try { origUnobserve(el); } catch (e) {}
            }, inner);
            inner.disconnect = exportFunction(function () {
              observed.clear();
              try { origDisconnect(); } catch (e) {}
            }, inner);
          } catch (e) {}
          return inner;
        }, handler);
        pageWin.IntersectionObserver = new pageWin.Proxy(OrigIO, handler);
        window.__aisIoHookOk = true;
      }
    }
  } catch (e) {}

  let port = null;

  function connect() {
    try {
      port = browser.runtime.connect({ name: "ais-muse" });
    } catch (e) {
      port = null;
      setTimeout(connect, 1000);
      return;
    }
    port.onMessage.addListener(async (m) => {
      if (!m || m.type !== "muse_eval") return;
      let out;
      try {
        out = await (0, eval)(m.js);
        if (typeof out !== "string") out = JSON.stringify(out);
      } catch (e) {
        out = JSON.stringify({
          ok: false, stage: "driver", e: String(e), url: location.href,
        });
      }
      try { port.postMessage({ type: "muse_result", id: m.id, r: out }); }
      catch (e) {}
    });
    port.onDisconnect.addListener(() => { port = null; setTimeout(connect, 1000); });
  }
  connect();
})();
