import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../theme/app_theme.dart';

/// 서버(Firebase Hosting `latest.json`)에서 내려받는 최신 Android APK 정보
class AppUpdateInfo {
  const AppUpdateInfo({
    required this.version,
    required this.buildNumber,
    required this.downloadUrl,
    this.releaseNotes = '',
  });

  final String version;
  final int buildNumber;
  final String downloadUrl;
  final String releaseNotes;

  factory AppUpdateInfo.fromJson(Map<String, dynamic> json) {
    return AppUpdateInfo(
      version: (json['version'] as String? ?? '').trim(),
      buildNumber: (json['buildNumber'] as num?)?.toInt() ?? 0,
      downloadUrl: (json['downloadUrl'] as String? ?? '').trim(),
      releaseNotes: (json['releaseNotes'] as String? ?? '').trim(),
    );
  }

  bool isNewerThan(int currentBuild) =>
      buildNumber > currentBuild && downloadUrl.isNotEmpty;
}

/// 앱 실행 시 최신 APK 버전을 확인하고, 새 버전이 있으면 즉시 다운로드 팝업을 띄우는 서비스
class AppUpdateService {
  AppUpdateService._();

  /// 현재 앱 버전 (pubspec.yaml의 version과 동일하게 유지)
  static const String currentVersion = '0.1.17';
  static const int currentBuildNumber = 24;

  static const String manifestUrl =
      'https://playcash-app.web.app/downloads/latest.json';

  static bool _checkedThisLaunch = false;

  /// 최신 버전 정보 조회 (실패/오프라인 시 null 반환)
  static Future<AppUpdateInfo?> fetchLatest({http.Client? client}) async {
    final httpClient = client ?? http.Client();
    final shouldClose = client == null;
    try {
      final uri = Uri.parse(
        '$manifestUrl?t=${DateTime.now().millisecondsSinceEpoch}',
      );
      final res = await httpClient.get(uri).timeout(const Duration(seconds: 4));
      if (res.statusCode < 200 || res.statusCode >= 300) return null;
      final decoded = jsonDecode(utf8.decode(res.bodyBytes));
      if (decoded is! Map<String, dynamic>) return null;
      return AppUpdateInfo.fromJson(decoded);
    } catch (e) {
      debugPrint('[AppUpdate] check notice: $e');
      return null;
    } finally {
      if (shouldClose) httpClient.close();
    }
  }

  /// 앱 실행 시 1회 호출: Android에서 새 APK가 있으면 강제 업데이트 팝업 노출 (미설치 시 이용 불가)
  static Future<void> checkAndPromptUpdate(
    BuildContext context, {
    bool force = false,
  }) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    if (!force && _checkedThisLaunch) return;
    _checkedThisLaunch = true;

    final info = await fetchLatest();
    if (info == null || !info.isNewerThan(currentBuildNumber)) return;
    if (!context.mounted) return;

    await showForceUpdateDialog(context, info);
  }

  /// 닫기·나중에 버튼 및 뒤로가기·바깥 터치가 모두 차단된 필수 업데이트 다이얼로그
  @visibleForTesting
  static Future<void> showForceUpdateDialog(
    BuildContext context,
    AppUpdateInfo info, {
    Future<bool> Function(Uri uri)? onLaunchDownload,
  }) async {
    final launchFn = onLaunchDownload ??
        (uri) => launchUrl(uri, mode: LaunchMode.externalApplication);

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => PopScope(
        canPop: false,
        child: AlertDialog(
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Icon(Icons.system_update_rounded, color: AppColors.gold),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '필수 업데이트 v${info.version} 안내',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '현재 버전(v$currentVersion)은 더 이상 이용할 수 없습니다.\n최신 버전(v${info.version})을 다운로드·설치해야 계속 이용할 수 있어요.',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
              if (info.releaseNotes.isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceHigh,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Text(
                    info.releaseNotes,
                    style: const TextStyle(fontSize: 12, height: 1.4),
                  ),
                ),
              ],
            ],
          ),
          actions: [
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () async {
                  final uri = Uri.tryParse(info.downloadUrl);
                  if (uri != null) {
                    await launchFn(uri);
                  }
                },
                icon: const Icon(Icons.download_rounded, size: 18),
                label: const Text('업데이트 받기'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
