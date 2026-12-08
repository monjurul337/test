import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

class PlatformDef {
  final String id;
  final String name;
  final String shortCode;
  final Color color;
  final double threshold;
  final bool harPending;
  const PlatformDef(this.id, this.name, this.shortCode, this.color, this.threshold, {this.harPending = false});
}

class ContentTypeDef {
  final String id;
  final String label;
  final String queueNode;
  final List<String> supported;
  const ContentTypeDef(this.id, this.label, this.queueNode, this.supported);
}

class ArchivePair {
  final String mainName;
  final Uint8List mainBytes;
  final String contentType;
  final String? previewName;
  final Uint8List? previewBytes;
  ArchivePair({
    required this.mainName,
    required this.mainBytes,
    required this.contentType,
    this.previewName,
    this.previewBytes,
  });
}

const kPlatforms = <PlatformDef>[
  PlatformDef('adobe', 'Adobe Stock', 'Ad', Color(0xFFFF3366), 25),
  PlatformDef('shutterstock', 'Shutterstock', 'SS', Color(0xFFEE2B24), 35),
  PlatformDef('pond5', 'Pond5', 'P5', Color(0xFF7C3AED), 25),
  PlatformDef('freepik', 'Freepik', 'FP', Color(0xFF0EA5E9), 25),
  PlatformDef('vecteezy', 'Vecteezy', 'VZ', Color(0xFFF59E0B), 25, harPending: true),
  PlatformDef('istock', 'iStock', 'iS', Color(0xFF00875A), 100, harPending: true),
];

const kContentTypes = <ContentTypeDef>[
  ContentTypeDef('VECTOR', 'Vector (EPS/AI/SVG)', 'vectorQueue', ['adobe', 'shutterstock', 'pond5', 'freepik', 'vecteezy', 'istock']),
  ContentTypeDef('PHOTO', 'Photo / Image', 'photoQueue', ['adobe', 'shutterstock', 'pond5', 'freepik', 'vecteezy', 'istock']),
  ContentTypeDef('VIDEO', 'Stock Video', 'videoQueue', ['adobe', 'shutterstock', 'pond5', 'freepik', 'vecteezy', 'istock']),
  ContentTypeDef('PSD', 'PSD Template', 'psdQueue', ['pond5', 'freepik', 'vecteezy']),
  ContentTypeDef('MOTION', 'Motion & Loops', 'motionQueue', ['adobe', 'shutterstock', 'pond5', 'freepik', 'vecteezy', 'istock']),
  ContentTypeDef('AUDIO', 'Audio & SFX', 'audioQueue', ['pond5']),
];

const kSecretKeys = [
  'FIREBASE_URL', 'FIREBASE_SECRET', 'R2_WORKER_URL', 'R2_AUTH_TOKEN',
  'TG_BOT_TOKEN', 'TG_CHAT_ID', 'GEMINI_API_KEY',
  'ADOBE_EMAIL', 'ADOBE_PASSWORD', 'ADOBE_GMAIL_USER', 'ADOBE_GMAIL_PASS',
  'SHUTTERSTOCK_USER', 'SHUTTERSTOCK_PASSWORD',
  'POND5_USER', 'POND5_PASSWORD',
  'FREEPIK_EMAIL', 'FREEPIK_PASSWORD',
  'VECTEEZY_EMAIL', 'VECTEEZY_PASSWORD',
  'ISTOCK_EMAIL', 'ISTOCK_PASSWORD',
];

const kAllQueueNodes = ['vectorQueue', 'photoQueue', 'videoQueue', 'psdQueue', 'motionQueue', 'audioQueue', 'uploadQueue'];
const kAiBlocked = {'shutterstock', 'pond5', 'istock'};
const kPausedPlatforms = {'vecteezy', 'istock'};
const kBannedTerms = {
  'adobe', 'shutterstock', 'freepik', 'vecteezy', 'pond5', 'istock', 'istockphoto', 'getty', 'getty images',
  'eps', 'eps10', 'svg', 'ai', 'psd', 'jpg', 'jpeg', 'png', 'mp4', '4k', 'hd',
  'royalty free', 'royalty-free', 'copyright', 'copyright free', 'trademark', 'vector file',
  'nike', 'adidas', 'apple', 'iphone', 'samsung', 'google', 'facebook', 'instagram', 'tiktok', 'disney', 'marvel',
};

String detectContentType(String fileName) {
  final ext = p.extension(fileName).toLowerCase();
  if (['.eps', '.svg', '.ai'].contains(ext)) return 'VECTOR';
  if (['.mp4', '.mov', '.avi', '.webm'].contains(ext)) return 'VIDEO';
  if (ext == '.psd') return 'PSD';
  if (['.mp3', '.wav', '.aiff', '.flac'].contains(ext)) return 'AUDIO';
  return 'PHOTO';
}

String formatBytes(int bytes) {
  if (bytes <= 0) return '';
  final kb = bytes / 1024.0;
  if (kb < 1024) return '${kb.toStringAsFixed(0)} KB';
  return '${(kb / 1024.0).toStringAsFixed(2)} MB';
}

List<String> sanitizeKeywords(List<String> raw) {
  final out = <String>[];
  final seen = <String>{};
  for (final k in raw) {
    final c = k.trim().toLowerCase();
    if (c.length >= 2 && !kBannedTerms.contains(c) && seen.add(c)) {
      out.add(c);
    }
    if (out.length >= 49) break;
  }
  return out;
}

int computeSeoScore(String title, List<String> keywords) {
  int score = 0;
  final tLen = title.trim().length;
  if (tLen >= 35 && tLen <= 120) {
    score += 35;
  } else if (tLen >= 15 && tLen <= 160) {
    score += 22;
  } else if (tLen > 0) {
    score += 10;
  }
  final n = keywords.length;
  if (n >= 35) {
    score += 45;
  } else if (n >= 20) {
    score += 35;
  } else if (n >= 10) {
    score += 22;
  } else if (n >= 5) {
    score += 12;
  }
  final hasBanned = keywords.any((k) => kBannedTerms.contains(k.toLowerCase()));
  if (!hasBanned && n > 0) score += 20;
  return score.clamp(0, 100);
}

List<ArchivePair> unpackSmartArchive(Uint8List zipBytes) {
  final archive = ZipDecoder().decodeBytes(zipBytes);
  final byStem = <String, List<MapEntry<String, Uint8List>>>{};
  for (final f in archive) {
    if (!f.isFile) continue;
    final name = p.basename(f.name).trim();
    if (name.isEmpty || name.startsWith('.') || f.name.contains('__MACOSX')) continue;
    final stem = p.basenameWithoutExtension(name).toLowerCase();
    byStem.putIfAbsent(stem, () => []).add(MapEntry(name, Uint8List.fromList(f.content as List<int>)));
  }

  final out = <ArchivePair>[];
  const masterExts = {'.eps', '.ai', '.svg', '.psd', '.mp4', '.mov', '.webm', '.wav', '.mp3', '.aiff', '.flac'};
  const imgExts = {'.jpg', '.jpeg', '.png', '.webp', '.tif', '.tiff'};

  for (final group in byStem.values) {
    MapEntry<String, Uint8List>? master;
    MapEntry<String, Uint8List>? img;
    for (final e in group) {
      final ext = p.extension(e.key).toLowerCase();
      if (master == null && masterExts.contains(ext)) master = e;
      if (img == null && imgExts.contains(ext)) img = e;
    }
    if (master != null) {
      out.add(ArchivePair(
        mainName: master.key,
        mainBytes: master.value,
        contentType: detectContentType(master.key),
        previewName: img?.key,
        previewBytes: img?.value,
      ));
    } else if (img != null) {
      out.add(ArchivePair(
        mainName: img.key,
        mainBytes: img.value,
        contentType: 'PHOTO',
      ));
    }
  }
  return out;
}
