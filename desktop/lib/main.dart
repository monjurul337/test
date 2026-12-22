import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_windows/webview_windows.dart';
import 'package:window_manager/window_manager.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    await windowManager.ensureInitialized();
    const opts = WindowOptions(
      size: Size(1400, 880),
      minimumSize: Size(920, 600),
      center: true,
      title: 'MJ Content Studio · Unified Microstock Content Studio',
    );
    await windowManager.waitUntilReadyToShow(opts, () async {
      await windowManager.show();
      await windowManager.focus();
    });
  }
  runApp(const AutomationHubWebViewApp());
}

class AutomationHubWebViewApp extends StatelessWidget {
  const AutomationHubWebViewApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MJ Content Studio',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.system,
      theme: ThemeData.light(useMaterial3: true).copyWith(
        scaffoldBackgroundColor: const Color(0xFFF7F6FB),
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF5A4BDA), brightness: Brightness.light),
      ),
      darkTheme: ThemeData.dark(useMaterial3: true).copyWith(
        scaffoldBackgroundColor: const Color(0xFF0E0F14),
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFFA89CFE), brightness: Brightness.dark),
      ),
      home: const _DesktopWebViewShell(),
    );
  }
}

class _DesktopWebViewShell extends StatefulWidget {
  const _DesktopWebViewShell();

  @override
  State<_DesktopWebViewShell> createState() => _DesktopWebViewShellState();
}

class _DesktopWebViewShellState extends State<_DesktopWebViewShell> {
  final WebviewController _controller = WebviewController();
  HttpServer? _server;
  bool _ready = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    try {
      final htmlBytes = await rootBundle.load('assets/web/index.html');
      final htmlData = htmlBytes.buffer.asUint8List();

      HttpServer server;
      try {
        server = await HttpServer.bind(InternetAddress.loopbackIPv4, 47831, shared: true);
      } catch (_) {
        server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      }
      _server = server;
      server.listen((HttpRequest req) async {
        if (req.uri.path == '/favicon.ico') {
          req.response.statusCode = HttpStatus.noContent;
          await req.response.close();
          return;
        }
        if (req.uri.path == '/api/sftp-upload' && req.method == 'POST') {
          req.response.headers.set('Content-Type', 'application/json; charset=utf-8');
          File? tmpFile;
          try {
            final q = req.uri.queryParameters;
            final host = (q['host'] ?? '').trim();
            final port = (q['port'] ?? '22').trim();
            final user = (q['user'] ?? '').trim();
            final pass = (q['pass'] ?? '').trim();
            final proto = (q['proto'] ?? 'sftp').trim().toLowerCase();
            final rawName = (q['filename'] ?? 'upload.bin').replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
            if (host.isEmpty || user.isEmpty || pass.isEmpty) {
              req.response.statusCode = 400;
              req.response.write(jsonEncode({'ok': false, 'error': 'Missing SFTP host/user/password'}));
              await req.response.close();
              return;
            }
            final tmpDir = await Directory.systemTemp.createTemp('ahub_sftp_');
            tmpFile = File('${tmpDir.path}${Platform.pathSeparator}$rawName');
            final sink = tmpFile.openWrite();
            await req.forEach(sink.add);
            await sink.flush();
            await sink.close();

            if (proto == 'ftps' || proto == 'ftp' || port == '21') {
              final scheme = proto == 'ftps' ? 'ftps' : 'ftp';
              final args = <String>[
                '-sS', '--max-time', '2400', '--connect-timeout', '60',
                if (proto == 'ftps') '--ftp-ssl',
                '-T', tmpFile.path,
                '-u', '$user:$pass',
                '$scheme://$host:$port/$rawName',
              ];
              final pr = await Process.run(Platform.isWindows ? 'curl.exe' : 'curl', args);
              if (pr.exitCode == 0) {
                req.response.write(jsonEncode({'ok': true, 'mode': 'native_ftps'}));
              } else {
                req.response.write(jsonEncode({'ok': false, 'fallback': 'r2', 'error': pr.stderr.toString()}));
              }
            } else {
              // Adobe SFTP port 22: try curl sftp:// if libssh2 is built-in, else tell UI to use seamless R2->GitHub SFTP bridge
              final pr = await Process.run(Platform.isWindows ? 'curl.exe' : 'curl', [
                '-sS', '--max-time', '2400', '--connect-timeout', '60',
                '-k', '-T', tmpFile.path,
                '-u', '$user:$pass',
                'sftp://$host:$port/$rawName',
              ]);
              if (pr.exitCode == 0) {
                req.response.write(jsonEncode({'ok': true, 'mode': 'native_sftp'}));
              } else {
                req.response.write(jsonEncode({'ok': false, 'fallback': 'r2', 'error': pr.stderr.toString()}));
              }
            }
          } catch (e) {
            req.response.write(jsonEncode({'ok': false, 'fallback': 'r2', 'error': e.toString()}));
          } finally {
            try { await tmpFile?.parent.delete(recursive: true); } catch (_) {}
            await req.response.close();
          }
          return;
        }
        req.response.headers.set('Content-Type', 'text/html; charset=utf-8');
        req.response.headers.set('Cache-Control', 'no-store');
        req.response.add(htmlData);
        await req.response.close();
      });

      await _controller.initialize();
      final isSystemDark = WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark;
      await _controller.setBackgroundColor(isSystemDark ? const Color(0xFF0E0F14) : const Color(0xFFF7F6FB));
      await _controller.setPopupWindowPolicy(WebviewPopupWindowPolicy.allow);
      await _controller.loadUrl('http://127.0.0.1:${server.port}/');

      if (mounted) {
        setState(() => _ready = true);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString());
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _server?.close(force: true);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF0E0F14) : const Color(0xFFF7F6FB);
    final cardColor = isDark ? const Color(0xFF15151D) : const Color(0xFFFFFFFF);
    final inkColor = isDark ? const Color(0xFFF6F6FE) : const Color(0xFF0F0E13);
    final mutedColor = isDark ? const Color(0xFFA6A4B8) : const Color(0xFF5F5D6B);
    final accentColor = isDark ? const Color(0xFFA89CFE) : const Color(0xFF5A4BDA);

    if (_error != null) {
      return Scaffold(
        backgroundColor: bgColor,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.error_outline, color: accentColor, size: 48),
                const SizedBox(height: 12),
                Text(
                  'WebView2 initialization failed',
                  style: TextStyle(color: inkColor, fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: mutedColor, fontSize: 13),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (!_ready) {
      return Scaffold(
        backgroundColor: bgColor,
        body: Center(
          child: Container(
            width: 300,
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 30),
            decoration: BoxDecoration(
              color: cardColor,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: accentColor.withOpacity(0.55), width: 1.5),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Image.asset('assets/icon/app_icon_256.png', width: 76, height: 76),
                ),
                const SizedBox(height: 16),
                Text(
                  'Welcome back',
                  style: TextStyle(color: inkColor, fontSize: 22, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: 170,
                  child: LinearProgressIndicator(
                    color: accentColor,
                    backgroundColor: accentColor.withOpacity(0.22),
                    minHeight: 5,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: bgColor,
      body: Webview(_controller),
    );
  }
}
