/// The installed app version, as written in the internal
/// generation log (the log card itself is hidden since v1.24.31).
///
/// v1.24.29 — a Task-mode failure names the installed build, so a
/// stale APK can be spotted at once: the strict Task-mode
/// confirmation (v1.24.27) only exists in builds >= 1.24.27, so a
/// job that RUNS in Chat/text mode instead of failing with
/// task_mode means the installed build predates it.
///
/// MUST match pubspec.yaml `version:` — update on every version
/// bump (a test in test/animation_task_mode_version_test.dart
/// enforces the match).
const String kAppVersion = '1.24.32+94';
