// Muse AI page bridge of the Android built-in browser (GeckoView).
// Runs at document_start on muse.ai pages only - the Android twin
// of the desktop CDP driver. Hooks URL.createObjectURL & <a download>
// clicks via Firefox wrappedJSObject + exportFunction (CSP-proof) so
// Noise-delivered fs.thumbnail / fs.raw image blobs are captured even
// in a headless 0x0 GeckoSession where lazy <img> tags never mount.
(() => {
  if (window.top !== window.self) return;
  window.__aisBlobs = window.__aisBlobs || [];
  window.__aisDownloadBlob = "";
  window.__aisCaptureDownload = false;

  try {
    const pageWin = window.wrappedJSObject;
    if (pageWin && typeof exportFunction === "function" && !pageWin.__aisMuseHooked) {
      pageWin.__aisMuseHooked = true;
      const origCreate = pageWin.URL && pageWin.URL.createObjectURL;
      if (typeof origCreate === "function") {
        const hookedCreate = function (obj) {
          const u = origCreate.apply(this, arguments);
          try {
            if (typeof u === "string" && u.startsWith("blob:") && obj &&
                typeof obj.size === "number" && obj.size > 25000 &&
                (!obj.type || /^image\//i.test(String(obj.type)))) {
              window.__aisBlobs.push({
                url: u,
                size: obj.size,
                type: String(obj.type || ""),
                t: Date.now(),
              });
              if (window.__aisBlobs.length > 40) window.__aisBlobs.shift();
            }
          } catch (e) {}
          return u;
        };
        pageWin.URL.createObjectURL = exportFunction(hookedCreate, pageWin.URL);
      }
      const aProto = pageWin.HTMLAnchorElement && pageWin.HTMLAnchorElement.prototype;
      const origClick = aProto && aProto.click;
      if (typeof origClick === "function") {
        const hookedClick = function () {
          try {
            const href = String(this.href || "");
            if (window.__aisCaptureDownload && href.startsWith("blob:")) {
              window.__aisDownloadBlob = href;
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
