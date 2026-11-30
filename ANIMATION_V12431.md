# ANIMATION v1.24.31 — Generation log card hidden

User order (2026-11-30): "Generation log hide rako".

- The Generation log card is GONE from the Animation screen
  (`lib/screens/animation_screen.dart`): the `if (s.logs.isNotEmpty)
  card(Icons.terminal_outlined, 'Generation log', ...)` block was
  removed, so the log never renders. UI-only change.
- Internal logging is UNTOUCHED: `AnimationService.logs`,
  `log()` (already capped at the newest 100 entries) and
  `clearLogs()` all stay, including the version-stamped
  `task_mode` failure line from v1.24.29 (the only way to spot a
  stale APK). They simply have no UI trigger now.
- The log was the only place a failure reason appeared, so the
  failed video card now shows its reason ITSELF: red error icon +
  the video's `error` text (max 3 lines). The old tooltip
  ("Failed — see Generation log") is gone. The Upload-all snack
  no longer points at the log either.
- The Ringtone screen keeps its own Generation log card — this
  change is Animation only.

Tests: `test/animation_generation_log_hidden_test.dart` — the log
card does not render even with logs seeded; internal logging
still records entries (and caps at 100); a failed card shows its
own failure reason.

Live check: generate a video, then scroll down — no Generation
log card should appear anywhere; a failed card must still show
its own failure reason.
