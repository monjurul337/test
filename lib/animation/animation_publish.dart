import 'dart:typed_data';

import '../distribute.dart';
import 'animation_cover.dart';
import 'animation_models.dart';
import 'animation_spec.dart';

/// Publishes a finished animation video to the panel, reusing the
/// exact R2 + Firebase queue flow the sets and ringtones use
/// ([uploadFileToR2] + [pushToDatabase]).
///
/// THE COVER GATE (v1.24.11, ported from Zedge v158/v159/v166/v168):
/// a video record never goes out without a thumbnail. The cover is
/// resolved here, in the order the user ordered — the user's picked
/// frame first (no gate), then a FRESH gate-passing capture from
/// the 3-4s window (a stored black thumb is never silently reused
/// when a good frame is now available), then the stored thumbUrl as
/// a last resort. When no cover bytes exist at all (and no stored
/// thumb), [publish] THROWS before the Firebase record is pushed —
/// the MP4 may already be on R2 (orphan file, acceptable; the
/// record is what matters) and the video stays on the device so the
/// upload can be retried. The caller must show the reason instead
/// of queuing a coverless record.
class AnimationPublisher {
  const AnimationPublisher();

  /// Accounts usable for publishing (name + DB URL set in Settings).
  static List<DistAccount> resolveTargets(DistConfig cfg, String target) {
    final usable = [
      for (final a in cfg.accounts)
        if (a.name.trim().isNotEmpty && a.dbUrl.trim().isNotEmpty) a
    ];
    if (usable.isEmpty) return const [];
    final t = target.trim().toLowerCase();
    if (t == 'all_accounts' || t == 'all') return usable;
    for (final a in usable) {
      if (a.name.toLowerCase() == t) return [a];
    }
    return [usable.first];
  }

  /// Uploads the MP4 + its cover JPG to R2 and pushes the queue
  /// record. Returns the Firebase push key + the thumbUrl the
  /// record carries (the caller stores it on the video so a
  /// re-upload can reuse it as a last resort). Throws when the
  /// cover cannot be resolved, the R2 worker fails, or the
  /// database push fails.
  Future<({String firebaseKey, String thumbUrl})> publish({
    required AnimationVideo video,
    required Uint8List videoBytes,
    required DistAccount account,
    required DistConfig config,
  }) async {
    if (videoBytes.isEmpty) {
      throw Exception('Video file is empty — nothing to upload.');
    }
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final fileName = 'animation_$stamp.mp4';
    final fileUrl = await uploadFileToR2(
      bytes: videoBytes,
      fileName: fileName,
      mime: 'video/mp4',
      workerUrl: config.r2WorkerUrl,
      folder: account.r2Folder,
    );
    final resolved = await resolveUploadCover(
      videoPath: video.localPath,
      durationSeconds: video.durationSeconds,
      pickedCoverTimeMs: video.pickedCoverTimeMs,
      storedThumbUrl: video.thumbUrl,
      uploadCover: (bytes) => uploadFileToR2(
        bytes: bytes,
        fileName: 'animation_${stamp}_thumb.jpg',
        mime: 'image/jpeg',
        workerUrl: config.r2WorkerUrl,
        folder: account.r2Folder,
      ),
    );
    final thumbUrl = resolved.thumbUrl;
    if (thumbUrl == null || thumbUrl.isEmpty) {
      throw Exception(
          'Thumbnail banano jayni — video Panel-e pathano hoyni. '
          '${resolved.error ?? 'cover capture failed'}. '
          'Video device-e ache, thumbnail thik hole abar upload korte parben.');
    }
    final record = buildRecord(
      video: video,
      fileName: fileName,
      fileUrl: fileUrl,
      thumbUrl: thumbUrl,
      size: videoBytes.length,
    );
    final key = await pushToDatabase(
      dbUrl: account.dbUrl,
      queuePath: config.queuePath,
      record: record,
      secret: account.secret,
    );
    return (firebaseKey: key, thumbUrl: thumbUrl);
  }

  /// The Firebase queue record of one video - field for field the
  /// shape the sets use, with video fields added.
  static Map<String, dynamic> buildRecord({
    required AnimationVideo video,
    required String fileName,
    required String fileUrl,
    required String thumbUrl,
    required int size,
  }) {
    final now = DateTime.now().millisecondsSinceEpoch;
    return {
      'name': fileName,
      'type': 'video/mp4',
      'size': size,
      'width': animationTargetWidth,
      'height': animationTargetHeight,
      'isMp3': false,
      'isImage': false,
      'isVideo': true,
      'contentType': video.panelType,
      'category': video.panelType,
      'fileUrl': fileUrl,
      'thumbUrl': thumbUrl,
      'title': video.title,
      'tags': video.tags,
      'description': video.description,
      'policyCheck': 'passed',
      'policyCheckedAt': now,
      'status': 'queued',
      'prompt': video.prompt,
      'durationSeconds': video.durationSeconds,
      'fps': video.fps,
      'fpsConverted': video.fpsConverted,
      'seamlessLoop': video.seamlessLoop,
      'accountSlot': video.accountSlot,
      'source': 'ai-image-studio-flutter',
      'createdAt': now,
    };
  }
}
