# ANIMATION_V12430 — Task mode ON button (v1.24.30)

User order (voice call 2026-11-30): "Task mode on button ta rako" — put
the Task mode ON button on the Animation screen.

## Reference

Zedge Studio v168 (the file he supplied) has this button:
`lib/animation_screen.dart:959-986` — a Row under the Seamless loop
switch: "Task mode" (13px semibold) + subtitle "Background-e banbe, sesh
hole janabe" (11px muted) on the left, a `Switch`
(`key: ValueKey('animTaskSwitch')`, value `engine.taskMode`, onChanged →
`engine.setTaskMode(v)`) on the right. In Zedge `taskMode` defaults true
and is a real user choice (OFF = chat mode).

## What changed (MJ)

`lib/screens/animation_screen.dart` — the same row, in the same place
(between the Seamless loop `SwitchListTile` and the HintText in the
Create card), with the same text and key.

**One critical difference from Zedge: in MJ Task mode is MANDATORY.**
There is no Chat fallback (v1.24.27/29 confirm logic — Chat-mode
generation is what put the watermark on his videos). So the switch is
**locked ON**:

- value is always `true`;
- tapping it to turn it OFF shows a Banglish snack ("Task mode off kora
  jabe na — Chat mode-e video banale watermark ashe, tai Task mode sob
  somoy ON thakbe") and stays ON;
- while a generation is running the switch is disabled (same as the
  Seamless loop switch).

No persistence needed (always ON). No Chat mode, no toggle that can
actually turn Task mode off, no change to the driver or generation
flow — UI only.

## Verification

- `flutter analyze`: 0 errors (baseline: 0 errors, 2 pre-existing
  warnings, 79 issues).
- Full suite: see the delivery report (the 5 pre-existing failures
  must remain the only ones).
- `test/animation_task_mode_switch_test.dart` (3 tests): switch present
  and ON by default; tapping it off keeps it ON and shows the note;
  disabled while running.
- Screenshots: `animation_v12430_top_dark.png` /
  `animation_v12430_top_light.png` — the Task mode row with the switch
  ON under Seamless loop.

## Honest limits

NOT live-tested; Kotlin CI is the first real compile. First live test:
open the Animation screen and see the Task mode switch ON under
Seamless loop — tapping it off must show the note and stay ON.
