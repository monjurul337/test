# MJ Studio v1.30.8 - Muse-only audit fix (scope narrowed by Monjurul: "Muse a dek sudu")
- Hidden muse tab: 180s ensure cap stacked on eval timeout (Dart timed out first) -> fire 20s, no_muse_tab retry waits; dead/error tab recreated once after 45s of no bridge.
- Remove = real sign-out: clear_muse extension command deletes muse.ai cookies, tab dropped, tombstone; Refresh cannot resurrect.
- Sign-in/Refresh now actually run the promised Test; pill never stuck on Checking; busy mutual exclusion; generation claims tab (Test/Recover/Refresh/Remove refuse mid-generation).
- Attach: preview required + upload settle before send; doubled-prompt guard; wait error phrases only after generation seen; download abort 60s.
- Desktop: persistent muse tab across snapshot/send/wait (was fresh tab per eval, closing the chat).
- Picker label wrap fixed; Recover ext webp/gif; overlay excluded from muse.ai; native pending/waiter leak + sign-in result poisoning guards; JPG <=8MB loop to q35.
- Cloud sync: Muse Remove tombstone syncs + deletes on apply; clear() notifies sync; hasSavedSession respects tombstone (removed session cannot resurrect).
