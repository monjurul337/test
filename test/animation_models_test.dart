import 'package:flutter_test/flutter_test.dart';
import 'package:mj_studio/animation/animation_models.dart';
import 'package:mj_studio/animation/animation_publish.dart';

AnimationVideo _video({bool fpsConverted = false, String coverPath = ''}) =>
    AnimationVideo(
      id: 'vid1',
      prompt: 'A neon jellyfish',
      masterPrompt: 'Create a vertical video animation: A neon jellyfish…',
      styleId: 'neon',
      durationSeconds: 8,
      seamlessLoop: true,
      accountSlot: 2,
      status: 'ready',
      localPath: '/tmp/vid1.mp4',
      coverPath: coverPath,
      fps: fpsConverted ? 60 : 24,
      fpsConverted: fpsConverted,
      title: 'Neon Jellyfish',
      tags: 'neon, jellyfish',
      description: 'A glowing jellyfish.',
      createdAt: 1700000000000,
    );

void main() {
  test('fps label never claims 60fps for a 24fps file', () {
    final pending = _video(fpsConverted: false);
    expect(pending.fps, 24);
    expect(pending.fpsLabel, contains('24fps'));
    expect(pending.fpsLabel, contains('60fps pending'));
    final done = _video(fpsConverted: true);
    expect(done.fps, 60);
    expect(done.fpsLabel, '60fps');
  });

  test('video JSON round-trips, including slot and fps state', () {
    final v = _video(fpsConverted: true, coverPath: '/tmp/vid1_cover.jpg');
    final back = AnimationVideo.fromJson(v.toJson());
    expect(back.id, 'vid1');
    expect(back.accountSlot, 2);
    expect(back.durationSeconds, 8);
    expect(back.fps, 60);
    expect(back.fpsConverted, isTrue);
    expect(back.coverPath, '/tmp/vid1_cover.jpg');
    expect(back.hasCover, isTrue);
    expect(back.width, 1620);
    expect(back.height, 2880);
    expect(back.panelType, 'CHARGING_ANIMATION');
  });

  test('video list encode/decode survives bad rows', () {
    final encoded = AnimationVideo.encodeList([_video()]);
    final decoded = AnimationVideo.decodeList(encoded);
    expect(decoded.length, 1);
    expect(decoded.first.prompt, 'A neon jellyfish');
    expect(AnimationVideo.decodeList('not json'), isEmpty);
    expect(AnimationVideo.decodeList('{}'), isEmpty);
  });

  test('publish record: video/mp4, charging animation, 1620x2880', () {
    final record = AnimationPublisher.buildRecord(
      video: _video(fpsConverted: true),
      fileName: 'animation_1.mp4',
      fileUrl: 'https://example.invalid/animation_1.mp4',
      thumbUrl: 'https://example.invalid/animation_1_thumb.jpg',
      size: 123456,
    );
    expect(record['type'], 'video/mp4');
    expect(record['isVideo'], isTrue);
    expect(record['isImage'], isFalse);
    expect(record['isMp3'], isFalse);
    expect(record['contentType'], 'CHARGING_ANIMATION');
    expect(record['width'], 1620);
    expect(record['height'], 2880);
    expect(record['fps'], 60);
    expect(record['fpsConverted'], isTrue);
    expect(record['durationSeconds'], 8);
    expect(record['seamlessLoop'], isTrue);
    expect(record['accountSlot'], 2);
    expect(record['thumbUrl'],
        'https://example.invalid/animation_1_thumb.jpg');
    expect(record['status'], 'queued');
  });

  test('publish record keeps the 24fps truth when not converted', () {
    final record = AnimationPublisher.buildRecord(
      video: _video(fpsConverted: false),
      fileName: 'animation_1.mp4',
      fileUrl: 'https://example.invalid/animation_1.mp4',
      thumbUrl: 'https://example.invalid/animation_1_thumb.jpg',
      size: 123456,
    );
    expect(record['fps'], 24);
    expect(record['fpsConverted'], isFalse);
  });
}
