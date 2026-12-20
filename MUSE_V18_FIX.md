# Muse AI Engine Fix (v1.30.18+86)

Root cause proven directly from live Android `Copy Muse Debug` dump:

1. **Why Android waited 15+ minutes even after Muse generated the image**:
   - In Android's hidden headless `GeckoSession` (`0x0` viewport, `top: -144`), Muse's lazy `IntersectionObserver` never mounted the generated `<img>` in the DOM (`imgs` contained only the `256x256` sidebar `space-icon` with `data-testid="hatch-nav-artifact-..."`).
   - However, the assistant reply's `React`, `Share`, and `More options` buttons **were** present in the DOM!
   - Also, Muse keeps an inactive `button[aria-label="Stop"]` mounted in the DOM even after generation finishes, which kept `generating()` permanently `true`.

2. **Permanent Fix (`More options` -> `Download` full-res `fs.raw` + CSP-proof Blob Hook)**:
   - `muse_bridge.js` now runs at `document_start` and installs a CSP-proof Firefox `wrappedJSObject` + `exportFunction` hook on `URL.createObjectURL` and `HTMLAnchorElement.prototype.click`.
   - `museWait()` detects the assistant reply's `More options` button (paired with `React`/`Share`), clicks `More options` -> `Download`, intercepts Muse's full-resolution `fs.raw` `blob:` download without triggering a browser popup, and returns the exact full-resolution image bytes (converted to `.jpg` if needed).
   - Sidebar `.space-icon` / `[data-testid*="hatch-nav-artifact"]` elements are strictly excluded as `chrome`, and `generating()` now ignores hidden/opacity-0/disabled `Stop` buttons.
