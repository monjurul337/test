// Muse AI page bridge of the Android built-in browser (GeckoView).
// Runs as a content script on muse.ai pages only - the Android twin
// of the desktop CDP driver. The app sends JS (the shared Muse driver
// from lib/muse_web.dart: type prompt -> send -> wait -> download the
// generated picture) and it runs HERE, inside the signed-in muse.ai
// tab, with the browser's own cookies/origin. No API key, nothing is
// copied out except the finished picture.
(() => {
  if (window.top !== window.self) return;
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
        // The app sends an expression (status probe or
        // "driverSource + museDrive(...)") that resolves to a JSON
        // string.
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
