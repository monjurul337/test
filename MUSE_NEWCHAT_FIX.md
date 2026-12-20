# Muse new-chat-per-command fix (v1.30.9)

Live report 2026-12-18: generation happened and an image came
back, but it was the WRONG image - the chat showed a Christmas
pudding character, the app result was an unrelated brown leather
bag. Generation ran in whatever chat was open and recovery
reloaded muse.ai home, so capture could grab an old/other
chat's image.

User order: every generation command uses a NEW chat; one
command (single or double reference images) = one chat; next
command = another new chat. Batch sets run serially, so each
set gets its own new chat.

Changes (lib/muse_web.dart, settings label):
- Phase 0 `museNewChat()` before every command: already-empty
  page passes; else click New chat and wait; else navigate to
  muse.ai root and Dart polls `museChatState()` in the fresh
  page (slow-net generous, up to ~4 min per round, 2 rounds).
- Empty verified before send: composer present, no login wall,
  no message bubbles, no big pictures (root/new route may have
  suggestion art - covered by the pre-send snapshot). Failure
  is stage `newchat` with diagnostics; never generates in the
  old chat.
- Unsent-send retry re-verifies a new empty chat after tab reset.
- Recovery scan stays in THIS chat only - no home reload, no
  history. Settings button renamed "Recover image (current
  chat)" and behaves the same.
- Candidate ranking: latest assistant-message portrait card
  first (message ancestor, then loaded, portrait, area, newest),
  so a decoy image elsewhere on the page cannot win.

Verified: simulated muse.ai harness (shipped driver, headless
Chrome) - old chat + New chat button -> generated captured, old
not returned; double reference in one chat -> ok; root
navigation -> empty verified, generated captured; already-empty
-> pass; stuck old chat -> not empty (would fail stage newchat);
decoy landscape image outside message -> portrait card in
assistant message captured, decoy not returned.
