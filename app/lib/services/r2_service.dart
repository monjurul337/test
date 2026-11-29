import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import '../models/models.dart';

class R2UploadResult {
  final String key;
  final String url;

  const R2UploadResult({required this.key, required this.url});
}

class R2Service {
  // Permanently embedded & hidden from UI (v19 R2 gateway)
  static const String _workerBaseUrl = 'https://zedgenew.edwardbales56.workers.dev';
  static const String _deleteProtocol = 'r2-delete-v1';

  static const String _queueKey = '_gmail_auto/queue.json';
  static const String _contactsKey = '_gmail_auto/contacts.json';
  static const String _historyKey = '_gmail_auto/history.json';

  const R2Service();

  static String _guessMimeType(String fileName) {
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.mp4')) return 'video/mp4';
    if (lower.endsWith('.mp3')) return 'audio/mpeg';
    if (lower.endsWith('.wav')) return 'audio/wav';
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.pdf')) return 'application/pdf';
    if (lower.endsWith('.zip')) return 'application/zip';
    if (lower.endsWith('.txt')) return 'text/plain';
    return 'application/octet-stream';
  }

  static String buildObjectUrl(String key) {
    final encoded = key.split('/').map(Uri.encodeComponent).join('/');
    return '$_workerBaseUrl/$encoded';
  }

  Future<Map<String, dynamic>> _getJson(String key) async {
    final resp = await http.get(Uri.parse(buildObjectUrl(key)));
    if (resp.statusCode == 404) return {};
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw Exception('Storage read failed (${resp.statusCode})');
    }
    return jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
  }

  Future<void> _putJson(String key, Map<String, dynamic> data) async {
    final bytes = utf8.encode(const JsonEncoder.withIndent('  ').convert(data));
    final resp = await http.post(
      Uri.parse('$_workerBaseUrl/'),
      headers: {
        'X-File-Name': key,
        'X-File-Type': 'application/json',
      },
      body: bytes,
    );
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw Exception('Storage save failed (${resp.statusCode})');
    }
  }

  Future<EmailQueue> fetchQueue() async {
    final data = await _getJson(_queueKey);
    if (data.isEmpty) return EmailQueue();
    return EmailQueue.fromJson(data);
  }

  Future<void> saveQueue(EmailQueue queue) async {
    await _putJson(_queueKey, queue.toJson());
  }

  Future<List<SavedContact>> fetchContacts() async {
    final data = await _getJson(_contactsKey);
    final list = data['contacts'] as List<dynamic>? ?? const [];
    return list
        .map((e) => SavedContact.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<void> saveContacts(List<SavedContact> contacts) async {
    await _putJson(_contactsKey, {
      'contacts': contacts.map((c) => c.toJson()).toList(),
    });
  }

  Future<List<SendLogEntry>> fetchHistory() async {
    final data = await _getJson(_historyKey);
    final list = data['logs'] as List<dynamic>? ?? const [];
    return list
        .map((e) => SendLogEntry.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// Uploads raw bytes to v19 R2 gateway:
  /// POST / with X-File-Name + X-File-Type -> returns {url, key}.
  Future<R2UploadResult> uploadFile({
    required String fileName,
    required Uint8List bytes,
  }) async {
    final uri = Uri.parse('$_workerBaseUrl/');
    final resp = await http.post(
      uri,
      headers: {
        'X-File-Name': fileName,
        'X-File-Type': _guessMimeType(fileName),
      },
      body: bytes,
    );
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw Exception('Storage upload failed (${resp.statusCode})');
    }
    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    final key = (data['key'] as String?) ?? fileName;
    final url = (data['url'] as String?) ?? buildObjectUrl(key);
    return R2UploadResult(key: key, url: url);
  }

  /// Deletes using v19 verified delete protocol:
  /// DELETE / JSON {url} + X-R2-Delete-Protocol: r2-delete-v1
  Future<void> deleteFile({required String fileName, String? url}) async {
    final targetUrl = (url != null && url.trim().isNotEmpty)
        ? url.trim()
        : buildObjectUrl(fileName);
    final uri = Uri.parse('$_workerBaseUrl/');
    final resp = await http.delete(
      uri,
      headers: {
        'Content-Type': 'application/json',
        'X-R2-Delete-Protocol': _deleteProtocol,
      },
      body: jsonEncode({'url': targetUrl}),
    );
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw Exception('Storage delete failed (${resp.statusCode})');
    }
    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    if (data['ok'] != true || data['absent'] != true) {
      throw Exception('Storage deletion could not be verified');
    }
  }
}
