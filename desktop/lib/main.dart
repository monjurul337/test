import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:webview_windows/webview_windows.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AutomationHubDesktopApp());
}

class AutomationHubDesktopApp extends StatelessWidget {
  const AutomationHubDesktopApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Automation Hub',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFFFFAB00),
        scaffoldBackgroundColor: const Color(0xFFFFFDF6),
      ),
      home: const WebPanelDesktopShell(),
    );
  }
}

class WebPanelDesktopShell extends StatefulWidget {
  const WebPanelDesktopShell({super.key});

  @override
  State<WebPanelDesktopShell> createState() => _WebPanelDesktopShellState();
}

class _WebPanelDesktopShellState extends State<WebPanelDesktopShell> {
  final WebviewController _controller = WebviewController();
  HttpServer? _server;
  String? _localUrl;
  bool _ready = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    try {
      final ByteData data = await rootBundle.load('assets/web/index.html');
      final Uint8List htmlBytes = data.buffer.asUint8List();

      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      _server = server;
      server.listen((HttpRequest req) async {
        req.response.headers.contentType = ContentType.html;
        req.response.headers.set('Cache-Control', 'no-cache');
        req.response.add(htmlBytes);
        await req.response.close();
      });

      final url = 'http://127.0.0.1:${server.port}/';
      _localUrl = url;

      if (Platform.isWindows) {
        await _controller.initialize();
        await _controller.setBackgroundColor(const Color(0xFFFFFDF6));
        await _controller.setPopupWindowPolicy(WebviewPopupWindowPolicy.allow);
        await _controller.loadUrl(url);
        if (mounted) setState(() => _ready = true);
      } else {
        await _openExternal(url);
        if (mounted) setState(() => _error = 'Opened Automation Hub in your default browser ($url)');
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'WebView2 initialization error: $e');
    }
  }

  Future<void> _openExternal(String url) async {
    try {
      if (Platform.isWindows) {
        await Process.run('cmd', ['/c', 'start', '', url]);
      } else if (Platform.isMacOS) {
        await Process.run('open', [url]);
      } else {
        await Process.run('xdg-open', [url]);
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _controller.dispose();
    _server?.close(force: true);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_ready) {
      return Scaffold(
        body: Webview(_controller),
      );
    }
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset('assets/icon/app_icon_256.png', width: 72, height: 72),
              const SizedBox(height: 16),
              const Text(
                'Automation Hub',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              if (_error == null) ...[
                const CircularProgressIndicator(color: Color(0xFFFFAB00)),
                const SizedBox(height: 12),
                const Text('Loading unified studio interface...'),
              ] else ...[
                Text(_error!, textAlign: TextAlign.center),
                if (_localUrl != null) ...[
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () => _openExternal(_localUrl!),
                    child: const Text('Open in Default Browser'),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}
