class QueuedFile {
  final String name;
  final String url;
  final int sizeBytes;
  final String uploadedAt;

  QueuedFile({
    required this.name,
    this.url = '',
    required this.sizeBytes,
    required this.uploadedAt,
  });

  bool get isDriveLink => sizeBytes > 18 * 1024 * 1024;

  String get formattedSize {
    if (sizeBytes < 1024) return '$sizeBytes B';
    if (sizeBytes < 1024 * 1024) {
      return '${(sizeBytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  factory QueuedFile.fromJson(Map<String, dynamic> json) => QueuedFile(
        name: json['name']?.toString() ?? '',
        url: json['url']?.toString() ?? '',
        sizeBytes: (json['size_bytes'] as num?)?.toInt() ?? 0,
        uploadedAt: json['uploaded_at']?.toString() ?? '',
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'url': url,
        'size_bytes': sizeBytes,
        'uploaded_at': uploadedAt,
      };
}

class EmailQueue {
  String subject;
  String body;
  List<String> to;
  List<String> cc;
  List<String> bcc;
  List<QueuedFile> files;
  bool clearQueueAfterSend;
  bool deleteR2AfterSend;
  String updatedAt;

  EmailQueue({
    this.subject = 'Daily Automated Delivery',
    this.body = '',
    List<String>? to,
    List<String>? cc,
    List<String>? bcc,
    List<QueuedFile>? files,
    this.clearQueueAfterSend = true,
    this.deleteR2AfterSend = true,
    this.updatedAt = '',
  })  : to = to ?? [],
        cc = cc ?? [],
        bcc = bcc ?? [],
        files = files ?? [];

  factory EmailQueue.fromJson(Map<String, dynamic> json) => EmailQueue(
        subject: json['subject']?.toString() ?? '',
        body: json['body']?.toString() ?? '',
        to: List<String>.from(json['to'] ?? const []),
        cc: List<String>.from(json['cc'] ?? const []),
        bcc: List<String>.from(json['bcc'] ?? const []),
        files: (json['files'] as List<dynamic>? ?? const [])
            .map((e) => QueuedFile.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
        clearQueueAfterSend: json['clear_queue_after_send'] ?? true,
        deleteR2AfterSend: json['delete_r2_after_send'] ?? true,
        updatedAt: json['updated_at']?.toString() ?? '',
      );

  Map<String, dynamic> toJson() => {
        'subject': subject,
        'body': body,
        'to': to,
        'cc': cc,
        'bcc': bcc,
        'files': files.map((f) => f.toJson()).toList(),
        'clear_queue_after_send': clearQueueAfterSend,
        'delete_r2_after_send': deleteR2AfterSend,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };
}

class SavedContact {
  final String name;
  final String email;

  SavedContact({required this.name, required this.email});

  factory SavedContact.fromJson(Map<String, dynamic> json) => SavedContact(
        name: json['name']?.toString() ?? '',
        email: json['email']?.toString() ?? '',
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'email': email,
      };
}

class SendLogEntry {
  final String timestamp;
  final String status;
  final String trigger;
  final String subject;
  final int recipientsCount;
  final List<String> filesSent;
  final String message;

  SendLogEntry({
    required this.timestamp,
    required this.status,
    required this.trigger,
    required this.subject,
    required this.recipientsCount,
    required this.filesSent,
    required this.message,
  });

  factory SendLogEntry.fromJson(Map<String, dynamic> json) => SendLogEntry(
        timestamp: json['timestamp']?.toString() ?? '',
        status: json['status']?.toString() ?? 'unknown',
        trigger: json['trigger']?.toString() ?? 'workflow_dispatch',
        subject: json['subject']?.toString() ?? '',
        recipientsCount: (json['recipients_count'] as num?)?.toInt() ?? 0,
        filesSent: List<String>.from(json['files_sent'] ?? const []),
        message: json['message']?.toString() ?? '',
      );
}

class AppSettings {
  final String githubOwner;
  final String githubRepo;
  final String githubBranch;
  final String githubToken;
  final bool darkMode;

  AppSettings({
    this.githubOwner = '',
    this.githubRepo = '',
    this.githubBranch = 'main',
    this.githubToken = '',
    this.darkMode = true,
  });

  bool get isGitHubConfigured =>
      githubOwner.trim().isNotEmpty &&
      githubRepo.trim().isNotEmpty &&
      githubToken.trim().isNotEmpty;

  AppSettings copyWith({
    String? githubOwner,
    String? githubRepo,
    String? githubBranch,
    String? githubToken,
    bool? darkMode,
  }) =>
      AppSettings(
        githubOwner: githubOwner ?? this.githubOwner,
        githubRepo: githubRepo ?? this.githubRepo,
        githubBranch: githubBranch ?? this.githubBranch,
        githubToken: githubToken ?? this.githubToken,
        darkMode: darkMode ?? this.darkMode,
      );
}
