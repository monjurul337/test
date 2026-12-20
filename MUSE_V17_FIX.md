# Muse AI Engine Fix (v1.30.17+85)

Root causes proven directly from a live `muse.ai` HAR capture:

1. **New Chat Route Fix (`/thread/new` vs `/`)**:
   - `https://muse.ai/` is `main_chat` (`is_primary_thread: true`) containing old chat history — never an empty new chat.
   - The real New Chat route is `https://muse.ai/thread/new` (`is_new_thread: true`), which soft-navigates to `/thread/<uuid>` upon sending.
   - `museChatStateObj()` now strictly rejects `/` (`isPrimaryRoot`) and existing `/thread/<uuid>` (`isExistingThread`) as non-empty, and `museNewChat()` clicks any `/thread/new` / "New Thread" button or navigates directly to `location.origin + '/thread/new'`.
   - `museSend()` also recognizes soft-navigation from `/thread/new` to `/thread/<uuid>` as `thread-created` send evidence.

2. **Noise-Delivered `blob:` Image Capture Priority**:
   - Muse delivers generated images over an end-to-end encrypted Noise WebSocket (`fs.thumbnail` / `fs.raw`) and renders them as `blob:` URLs inside the chat thread.
   - `fetchBuf()` now reads `blob:` / `data:` URLs cleanly via direct `fetch(u)` without unnecessary CORS credentials/headers.
   - `candidates()` prioritizes `isBlob` candidates over static `https://muse.ai/...` UI assets, paired with `v1.30.15`'s `384px` / `25 KB` floor and strict post-bubble / pre-composer scoping.
