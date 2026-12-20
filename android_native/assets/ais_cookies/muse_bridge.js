// Muse AI page bridge of the Android built-in browser (GeckoView).
// Runs at document_start on muse.ai pages only - the Android twin
// of the desktop CDP driver. Hooks URL.createObjectURL, URL.revokeObjectURL
// (defers revoke 60s so immediate post-download revoke never breaks fetch),
// and <a download> clicks via Firefox wrappedJSObject + exportFunction.
(() => {
  if (window.top !== window.self) return;
  window.__aisBlobs = window.__aisBlobs || [];
  window.__aisDownloadBlob = "";
  window.__aisDownloadBlobAt = 0;
  window.__aisCaptureDownload = false;
  window.__aisMuseHookOk = false;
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
              window.__aisDownloadBlobAt = Date.now();
              return;
            }
          } catch (e) {}
          return origClick.apply(this, arguments);
        };
        aProto.click = exportFunction(hookedClick, aProto);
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
