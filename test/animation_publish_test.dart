// v1.24.11 — upload-cover + panel-type tests (ported from Zedge
// v168's uploadVideoToPanel / video_cover behaviour, adapted to MJ).
//
// What is covered here:
//  * queue record fields for BOTH panel types (Charging Animation
//    default, Live Wallpaper when picked on the card);
//  * panel-type normalise + label;
//  * cover luminance (bright vs black frame) + the 3-4s window;
//  * resolveUploadCover order: picked frame first (NO gate),
//    then a FRESH gate-passing capture (beats the stored thumb),
//    then the stored thumbUrl as a last resort, then fail-closed
//    (null thumbUrl + a reason — the caller must throw before
//    pushing the Firebase record);
//  * pickedCoverTimeMs survives a JSON round-trip.
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:mj_studio/animation/animation_cover.dart';
import 'package:mj_studio/animation/animation_models.dart';
import 'package:mj_studio/animation/animation_publish.dart';

AnimationVideo _video({String panelType = kDefaultVideoPanelType}) =>
    AnimationVideo(
      id: 'v1',
      prompt: 'neon city rain',
      masterPrompt: 'neon city rain',
      styleId: 'neon',
      durationSeconds: 8,
      seamlessLoop: true,
      accountSlot: 1,
      panelType: panelType,
      title: 'Neon City Rain',
      tags: 'neon, city',
      description: 'A neon city in the rain.',
      createdAt: 0,
    );

Uint8List _jpeg(int r, int g, int b) {
  final image = img.Image(width: 32, height: 32);
  for (var y = 0; y < 32; y++) {
    for (var x = 0; x < 32; x++) {
      image.setPixelRgb(x, y, r, g, b);
    }
  }
  return Uint8List.fromList(img.encodeJpg(image));
}

void main() {
  group('panel type', () {
    test('normalize: only Live Wallpaper survives, everything else is Charging',
        () {
      expect(normalizeVideoPanelType('LIVE_WALLPAPER'),
          kVideoPanelTypeLive);
      expect(normalizeVideoPanelType('CHARGING_ANIMATION'),
          kVideoPanelTypeCharging);
      expect(normalizeVideoPanelType(null), kVideoPanelTypeCharging);
      expect(normalizeVideoPanelType('bogus'), kVideoPanelTypeCharging);
      expect(normalizeVideoPanelType(''), kVideoPanelTypeCharging);
    });

    test('label: Charging Animation / Live Wallpaper', () {
      expect(videoPanelTypeLabel(kVideoPanelTypeCharging),
          'Charging Animation');
      expect(
          videoPanelTypeLabel(kVideoPanelTypeLive), 'Live Wallpaper');
    });

    test('queue record: Charging Animation by default', () {
      final record = AnimationPublisher.buildRecord(
        video: _video(),
        fileName: 'animation_1.mp4',
        fileUrl: 'https://r2.example/animation_1.mp4',
        thumbUrl: 'https://r2.example/animation_1_thumb.jpg',
        size: 12345,
      );
      expect(record['isVideo'], true);
      expect(record['contentType'], 'CHARGING_ANIMATION');
      expect(record['category'], 'CHARGING_ANIMATION');
      expect(record['thumbUrl'], 'https://r2.example/animation_1_thumb.jpg');
      expect(record['status'], 'queued');
      expect(record['type'], 'video/mp4');
    });

    test('queue record: Live Wallpaper when picked on the card', () {
      final record = AnimationPublisher.buildRecord(
        video: _video(panelType: kVideoPanelTypeLive),
        fileName: 'animation_1.mp4',
        fileUrl: 'https://r2.example/animation_1.mp4',
        thumbUrl: 'https://r2.example/animation_1_thumb.jpg',
        size: 12345,
      );
      expect(record['contentType'], 'LIVE_WALLPAPER');
      expect(record['category'], 'LIVE_WALLPAPER');
      expect(record['isVideo'], true);
      expect(record['thumbUrl'], isNotEmpty);
    });
  });

  group('cover luminance + window', () {
    test('bright frame measures ~255, black frame ~0', () {
      expect(coverFrameLuminance(_jpeg(255, 255, 255)), closeTo(255, 1));
      expect(coverFrameLuminance(_jpeg(0, 0, 0)), closeTo(0, 1));
      // Mid grey passes the gate; near-black does not.
      expect(coverFrameLuminance(_jpeg(128, 128, 128))!,
          greaterThan(kCoverMinLuminance));
      expect(coverFrameLuminance(_jpeg(5, 5, 5))!,
          lessThan(kCoverMinLuminance));
    });

    test('undecodable bytes measure null', () {
      expect(coverFrameLuminance(Uint8List.fromList([1, 2, 3])), isNull);
    });

    test('window: 8s clip samples 3-4s', () {
      expect(coverWindowTimesMs(8), [3000, 3250, 3500, 3750, 4000]);
    });

    test('window: unknown duration uses the fixed window', () {
      expect(coverWindowTimesMs(0), [3000, 3250, 3500, 3750, 4000]);
    });

    test('window: 4s clip clamps the last point inside the clip', () {
      expect(coverWindowTimesMs(4), [3000, 3250, 3500, 3750, 3960]);
    });

    test('window: 2s clip spreads five points across its middle', () {
      final times = coverWindowTimesMs(2);
      expect(times.length, 5);
      expect(times.first, greaterThan(0));
      expect(times.last, lessThanOrEqualTo(1960));
    });

    test('candidates use the same window', () {
      expect(coverCandidateTimesMs(8), coverWindowTimesMs(8));
    });
  });

  group('resolveUploadCover', () {
    const stored = 'https://r2.example/old_thumb.jpg';
    final bright = _jpeg(200, 200, 200);
    final black = _jpeg(0, 0, 0);

    test('picked frame wins, NO gate — a dark pick is the user\'s choice',
        () async {
      var capturedAt = -1;
      var uploaded = 0;
      final resolved = await resolveUploadCover(
        videoPath: '/tmp/fake.mp4',
        durationSeconds: 8,
        pickedCoverTimeMs: 3500,
        storedThumbUrl: stored,
        uploadCover: (bytes) async {
          uploaded++;
          expect(bytes, black); // dark pick is uploaded as-is
          return 'https://r2.example/picked_thumb.jpg';
        },
        captureAt: (path, timeMs) async {
          capturedAt = timeMs;
          return black;
        },
        captureBest: (path, seconds) async {
          fail('fresh capture must not run when the pick works');
        },
      );
      expect(capturedAt, 3500);
      expect(uploaded, 1);
      expect(resolved.thumbUrl, 'https://r2.example/picked_thumb.jpg');
      expect(resolved.error, isNull);
    });

    test('fresh gate-passing frame beats the stored thumbUrl', () async {
      var uploaded = 0;
      final resolved = await resolveUploadCover(
        videoPath: '/tmp/fake.mp4',
        durationSeconds: 8,
        pickedCoverTimeMs: -1,
        storedThumbUrl: stored,
        uploadCover: (bytes) async {
          uploaded++;
          expect(bytes, bright);
          return 'https://r2.example/fresh_thumb.jpg';
        },
        captureBest: (path, seconds) async => (bytes: bright, error: null),
      );
      expect(uploaded, 1);
      // The stored (possibly black) thumb is NOT reused.
      expect(resolved.thumbUrl, 'https://r2.example/fresh_thumb.jpg');
    });

    test('picked frame missing falls through to fresh capture', () async {
      final resolved = await resolveUploadCover(
        videoPath: '/tmp/fake.mp4',
        durationSeconds: 8,
        pickedCoverTimeMs: 3500,
        storedThumbUrl: stored,
        uploadCover: (bytes) async => 'https://r2.example/fresh_thumb.jpg',
        captureAt: (path, timeMs) async => null,
        captureBest: (path, seconds) async => (bytes: bright, error: null),
      );
      expect(resolved.thumbUrl, 'https://r2.example/fresh_thumb.jpg');
    });

    test('no frame anywhere reuses the stored thumbUrl (last resort)',
        () async {
      var uploaded = 0;
      final resolved = await resolveUploadCover(
        videoPath: '/tmp/fake.mp4',
        durationSeconds: 8,
        pickedCoverTimeMs: -1,
        storedThumbUrl: stored,
        uploadCover: (bytes) async {
          uploaded++;
          return 'https://r2.example/never.jpg';
        },
        captureBest: (path, seconds) async =>
            (bytes: null, error: 'cover capture failed: no frame'),
      );
      expect(uploaded, 0);
      expect(resolved.thumbUrl, stored);
      expect(resolved.error, isNull);
    });

    test('no frame + no stored thumb fails CLOSED (null thumb + reason)',
        () async {
      final resolved = await resolveUploadCover(
        videoPath: '/tmp/fake.mp4',
        durationSeconds: 8,
        pickedCoverTimeMs: -1,
        storedThumbUrl: '',
        uploadCover: (bytes) async => 'https://r2.example/never.jpg',
        captureBest: (path, seconds) async =>
            (bytes: null, error: 'cover capture failed: no frame'),
      );
      expect(resolved.thumbUrl, isNull);
      expect(resolved.error, contains('cover capture failed'));
    });
  });

  group('picked cover persistence', () {
    test('pickedCoverTimeMs survives a JSON round-trip', () {
      final v = _video()..pickedCoverTimeMs = 3750;
      final back = AnimationVideo.fromJson(v.toJson());
      expect(back.pickedCoverTimeMs, 3750);
      expect(back.panelType, 'CHARGING_ANIMATION');
    });

    test('no pick defaults to -1 and normalises the panel type', () {
      final back = AnimationVideo.fromJson(_video().toJson());
      expect(back.pickedCoverTimeMs, -1);
      final live = AnimationVideo.fromJson(
          _video(panelType: kVideoPanelTypeLive).toJson());
      expect(live.panelType, 'LIVE_WALLPAPER');
    });
  });
}
