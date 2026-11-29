import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/models.dart';

class GitHubService {
  static const String workflowFile = 'gmail-automation.yml';
  final AppSettings settings;

  GitHubService(this.settings);

  Map<String, String> get _headers => {
        'Authorization': 'Bearer ${settings.githubToken.trim()}',
        'Accept': 'application/vnd.github+json',
        'X-GitHub-Api-Version': '2022-11-28',
        'Content-Type': 'application/json',
      };

  String get _repoPath =>
      'https://api.github.com/repos/${settings.githubOwner.trim()}/${settings.githubRepo.trim()}';

  /// Triggers `.github/workflows/gmail-automation.yml` via workflow_dispatch.
  Future<void> triggerSendNow() async {
    final uri = Uri.parse(
      '$_repoPath/actions/workflows/$workflowFile/dispatches',
    );
    final resp = await http.post(
      uri,
      headers: _headers,
      body: jsonEncode({'ref': settings.githubBranch.trim()}),
    );
    if (resp.statusCode != 204 && (resp.statusCode < 200 || resp.statusCode >= 300)) {
      throw Exception('Trigger workflow failed (${resp.statusCode}): ${resp.body}');
    }
  }

  /// Lists recent GitHub Actions workflow runs for gmail-automation.yml.
  Future<List<Map<String, dynamic>>> fetchWorkflowRuns() async {
    final uri = Uri.parse(
      '$_repoPath/actions/workflows/$workflowFile/runs?per_page=10',
    );
    final resp = await http.get(uri, headers: _headers);
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw Exception('Fetch runs failed (${resp.statusCode}): ${resp.body}');
    }
    final payload = jsonDecode(resp.body) as Map<String, dynamic>;
    final runs = payload['workflow_runs'] as List<dynamic>? ?? const [];
    return runs.map((e) => Map<String, dynamic>.from(e)).toList();
  }
}
