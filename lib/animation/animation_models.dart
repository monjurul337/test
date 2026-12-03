import 'dart:convert';

import 'animation_spec.dart';

/// Panel section a video is filed under (the record's contentType
/// + category). Charging Animation is the default; Live Wallpaper
/// when the user picks it on the card. Locked once the video is
/// queued (published) — the panel record is already filed by then.
const String kVideoPanelTypeCharging = 'CHARGING_ANIMATION';
const String kVideoPanelTypeLive = 'LIVE_WALLPAPER';
const String kDefaultVideoPanelType = kVideoPanelTypeCharging;

/// Anything that is not Live Wallpaper normalises to Charging
/// Animation (old records, typos, null).
String normalizeVideoPanelType(String? raw) =>
    raw == kVideoPanelTypeLive ? kVideoPanelTypeLive : kVideoPanelTypeCharging;

/// Short label for the panel-type chips on the video card.
String videoPanelTypeLabel(String type) =>
    type == kVideoPanelTypeLive ? 'Live Wallpaper' : 'Charging Animation';

/// One generated animation video in the Animation Studio library.
///
/// Status flow: queued -> generating -> ready (or failed). Uploaded
/// videos keep `published == true` with the Firebase key.
/// `fps` is the frame rate the FILE actually has: 60 only when
/// `fpsConverted` is true, otherwise the native 24. The UI must never
/// show 60fps for a file whose `fpsConverted` is false.
class AnimationVideo {
  AnimationVideo({
    required this.id,
    required this.prompt,
    required this.masterPrompt,
    required this.styleId,
    required this.durationSeconds,
    required this.seamlessLoop,
    required this.accountSlot,
    this.modelId = 'neon',
    this.status = 'queued',
    this.localPath = '',
    this.coverPath = '',
    this.width = animationTargetWidth,
    this.height = animationTargetHeight,
    this.fps = animationFpsNative,
    this.fpsConverted = false,
    this.fpsNote = '',
    this.panelType = kDefaultVideoPanelType,
    this.pickedCoverTimeMs = -1,
    this.title = '',
    this.tags = '',
    this.description = '',
    this.metadataFailed = false,
    this.fileUrl = '',
    this.thumbUrl = '',
    this.published = false,
    this.dbName = '',
    this.firebaseKey = '',
    this.error = '',
    required this.createdAt,
  });

  final String id;
  final String prompt;
  final String masterPrompt;
  final String styleId;
  // v1.24.27 — NOT final: finishProcessing corrects this from the
  // delivered file's MEASURED length (a 10s delivery the cloud did
  // not extend stays whatever it measured — the card must show the
  // real length, never a labelled 10s that is really 8s).
  int durationSeconds;
  final bool seamlessLoop;

  /// v1.24.11 — the Gemini chat model that generated this video
  /// ('neon' default; see animation_spec.dart). Recorded per video
  /// so the Neon no-watermark claim can be checked against the
  /// actual file later.
  final String modelId;

  /// The account whose session generated this video — always 1,
  /// the single Settings-Gmail account (v1.24.12; kept so old
  /// library rows still decode).
  final int accountSlot;

  String status;
  String localPath;
  String coverPath;
  int width;
  int height;
  int fps;
  bool fpsConverted;
  String fpsNote;
  String panelType;
  /// v1.24.11 — the user's manual cover pick (milliseconds into
  /// the clip, -1 = no pick / Auto). Honoured at upload with NO
  /// luminance gate — the user saw the frame and chose it. -1
  /// means the automatic 3-4s capture runs instead. Persisted so a
  /// re-upload uses the same pick.
  int pickedCoverTimeMs;

  String title;
  String tags;
  String description;

  /// v1.24.18 — the AUTO AI metadata fetch (v161 pattern from Zedge)
  /// failed for this video: the video itself stays ready and usable,
  /// the card shows the Banglish note + manual retry, and a later
  /// success (or a full manual edit) clears the flag. Persisted so a
  /// failed fetch survives an app restart and is not retried silently
  /// on every screen open.
  bool metadataFailed;
  String fileUrl;
  String thumbUrl;
  bool published;
  String dbName;
  String firebaseKey;
  String error;
  final int createdAt;

  /// The fps label the UI may show. Never claims 60fps for a 24fps
  /// file: conversion-pending files say so plainly.
  String get fpsLabel =>
      fpsConverted ? '60fps' : '24fps — 60fps pending';

  bool get isReady => status == 'ready' || status == 'published';
  bool get hasCover =>
      coverPath.isNotEmpty;

  Map<String, dynamic> toJson() => {
        'id': id,
        'prompt': prompt,
        'masterPrompt': masterPrompt,
        'styleId': styleId,
        'durationSeconds': durationSeconds,
        'seamlessLoop': seamlessLoop,
        'modelId': modelId,
        'accountSlot': accountSlot,
        'status': status,
        'localPath': localPath,
        'coverPath': coverPath,
        'width': width,
        'height': height,
        'fps': fps,
        'fpsConverted': fpsConverted,
        'fpsNote': fpsNote,
        'panelType': panelType,
        'pickedCoverTimeMs': pickedCoverTimeMs,
        'title': title,
        'tags': tags,
        'description': description,
        'metadataFailed': metadataFailed,
        'fileUrl': fileUrl,
        'thumbUrl': thumbUrl,
        'published': published,
        'dbName': dbName,
        'firebaseKey': firebaseKey,
        'error': error,
        'createdAt': createdAt,
      };

  factory AnimationVideo.fromJson(Map<String, dynamic> j) => AnimationVideo(
        id: (j['id'] ?? '').toString(),
        prompt: (j['prompt'] ?? '').toString(),
        masterPrompt: (j['masterPrompt'] ?? '').toString(),
        styleId: (j['styleId'] ?? 'neon').toString(),
        durationSeconds: (j['durationSeconds'] as num?)?.toInt() ?? 8,
        seamlessLoop: j['seamlessLoop'] == true,
        modelId: (j['modelId'] ?? 'neon').toString(),
        accountSlot: (j['accountSlot'] as num?)?.toInt() ?? 1,
        status: (j['status'] ?? 'queued').toString(),
        localPath: (j['localPath'] ?? '').toString(),
        coverPath: (j['coverPath'] ?? '').toString(),
        width: (j['width'] as num?)?.toInt() ?? animationTargetWidth,
        height: (j['height'] as num?)?.toInt() ?? animationTargetHeight,
        fps: (j['fps'] as num?)?.toInt() ?? animationFpsNative,
        fpsConverted: j['fpsConverted'] == true,
        fpsNote: (j['fpsNote'] ?? '').toString(),
        panelType:
            normalizeVideoPanelType((j['panelType'] ?? 'CHARGING_ANIMATION').toString()),
        pickedCoverTimeMs:
            (j['pickedCoverTimeMs'] as num?)?.toInt() ?? -1,
        title: (j['title'] ?? '').toString(),
        tags: (j['tags'] ?? '').toString(),
        description: (j['description'] ?? '').toString(),
        metadataFailed: j['metadataFailed'] == true,
        fileUrl: (j['fileUrl'] ?? '').toString(),
        thumbUrl: (j['thumbUrl'] ?? '').toString(),
        published: j['published'] == true,
        dbName: (j['dbName'] ?? '').toString(),
        firebaseKey: (j['firebaseKey'] ?? '').toString(),
        error: (j['error'] ?? '').toString(),
        createdAt: (j['createdAt'] as num?)?.toInt() ?? 0,
      );

  static List<AnimationVideo> decodeList(String raw) {
    try {
      final v = jsonDecode(raw);
      if (v is! List) return const [];
      return [
        for (final e in v)
          if (e is Map) AnimationVideo.fromJson(Map<String, dynamic>.from(e))
      ];
    } catch (_) {
      return const [];
    }
  }

  static String encodeList(List<AnimationVideo> items) =>
      jsonEncode([for (final v in items) v.toJson()]);
}

/// THE single Gemini account for Animation Studio (v1.24.12 — the
/// 5 slots are gone). It holds ONLY a Gemini web session JSON (the
/// same shape GeminiWebStore keeps) plus a plan tag the user picked
/// himself. The account's identity is the Gmail in Settings
/// (`CloudSync.email`) — the session JSON carries cookies only, so
/// the app can never read an email out of it and never guesses one.
///
/// * `plan` starts [AnimationPlan.unknown] and is set ONLY by the
///   user picking Pro / Free for the account. It is never inferred
///   from the email, and no account (including any account the user
///   mentioned in chat) is ever pre-labelled Pro.
class AnimationAccountSlot {
  AnimationAccountSlot({
    required this.index,
    this.plan = AnimationPlan.unknown,
    this.hasSession = false,
  });

  /// Always 1 — the one account.
  final int index;
  AnimationPlan plan;

  /// True when a session JSON is stored for this account.
  bool hasSession;

  String get label => 'Account $index';

  Map<String, dynamic> toJson() => {
        'index': index,
        'plan': plan.name,
        'hasSession': hasSession,
      };

  factory AnimationAccountSlot.fromJson(Map<String, dynamic> j) =>
      AnimationAccountSlot(
        index: (j['index'] as num?)?.toInt() ?? 1,
        plan: AnimationPlanLabel.fromId((j['plan'] ?? '').toString()),
        hasSession: j['hasSession'] == true,
      );
}
