import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../services/steam_service.dart';
import '../theme/app_theme.dart';

/// 모바일 네이티브(Android/iOS) 전용 인앱 웹뷰 스팀 로그인 화면
class SteamLoginWebViewScreen extends StatefulWidget {
  const SteamLoginWebViewScreen({super.key});

  static Future<String?> show(BuildContext context) {
    return Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => const SteamLoginWebViewScreen(),
        fullscreenDialog: true,
      ),
    );
  }

  @override
  State<SteamLoginWebViewScreen> createState() => _SteamLoginWebViewScreenState();
}

class _SteamLoginWebViewScreenState extends State<SteamLoginWebViewScreen> {
  late final WebViewController _controller;
  bool _isLoading = true;
  String? _extractedSteamId;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (url) {
            _checkUrl(url);
            setState(() => _isLoading = true);
          },
          onPageFinished: (url) {
            _checkUrl(url);
            setState(() => _isLoading = false);
          },
          onNavigationRequest: (NavigationRequest request) {
            if (_checkUrl(request.url)) {
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
        ),
      )
      ..loadRequest(SteamService.buildOpenIdUrl());
  }

  bool _checkUrl(String url) {
    if (url.contains('playcash-app.web.app') ||
        url.contains('openid.claimed_id') ||
        url.contains('/openid/id/')) {
      final steamId = SteamService.extractSteamId(url);
      if (steamId != null && _extractedSteamId == null) {
        _extractedSteamId = steamId;
        if (mounted) {
          Navigator.of(context).pop(steamId);
        }
        return true;
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF171A21),
      appBar: AppBar(
        backgroundColor: const Color(0xFF171A21),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Row(
          children: [
            Icon(Icons.shield_outlined, color: AppColors.blue, size: 20),
            SizedBox(width: 8),
            Text(
              'Steam 공식 로그인',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white70),
            onPressed: () => _controller.reload(),
          ),
        ],
        bottom: _isLoading
            ? const PreferredSize(
                preferredSize: Size.fromHeight(2),
                child: LinearProgressIndicator(
                  backgroundColor: Colors.transparent,
                  valueColor: AlwaysStoppedAnimation<Color>(AppColors.blue),
                ),
              )
            : null,
      ),
      body: WebViewWidget(controller: _controller),
    );
  }
}
