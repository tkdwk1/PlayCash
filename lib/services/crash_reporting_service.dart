import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../data/legal_content.dart';

/// P2-08: 클라이언트 오류/크래시 기록 항목
class CrashReportEntry {
  const CrashReportEntry({
    required this.message,
    required this.fatal,
    required this.timestamp,
    this.reason,
    this.stackTrace,
  });

  final String message;
  final bool fatal;
  final DateTime timestamp;
  final String? reason;
  final String? stackTrace;
}

/// P2-08: Firebase Crashlytics + 서버 오류 알림 통합 서비스
/// - 모바일/macOS: Firebase Crashlytics SDK(`FlutterError.onError`, `PlatformDispatcher.instance.onError`)
/// - 전체 플랫폼(Web 포함): 서버 `reportClientError`로 오류 로그 기록 및 치명 오류 시 운영자 FCM 푸시 알림
class CrashReportingService {
  CrashReportingService._();

  static const String _functionsBaseUrl =
      'https://us-central1-playcash-app.cloudfunctions.net';

  static bool _initialized = false;
  static bool mockMode = false;
  static final List<CrashReportEntry> _recentErrors = [];
  static final Map<String, DateTime> _lastSentByKey = {};

  static List<CrashReportEntry> get recentErrors =>
      List<CrashReportEntry>.unmodifiable(_recentErrors);

  static void clearRecentErrors() {
    _recentErrors.clear();
    _lastSentByKey.clear();
  }

  /// 앱 시작 시 1회 초기화 (Firebase.initializeApp 이후 호출)
  static Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    if (!kIsWeb && !mockMode) {
      try {
        await FirebaseCrashlytics.instance
            .setCrashlyticsCollectionEnabled(!kDebugMode);
      } catch (e) {
        debugPrint('[CrashReporting] Crashlytics init notice: $e');
      }
    }

    final previousFlutterError = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails details) {
      previousFlutterError?.call(details);
      if (!kIsWeb && !mockMode) {
        try {
          FirebaseCrashlytics.instance.recordFlutterFatalError(details);
        } catch (_) {}
      }
      unawaited(
        recordError(
          details.exception,
          details.stack,
          fatal: true,
          reason: details.context?.toDescription() ?? 'FlutterError',
          skipCrashlytics: true,
        ),
      );
    };

    PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      unawaited(
        recordError(
          error,
          stack,
          fatal: true,
          reason: 'PlatformDispatcher.onError',
        ),
      );
      return true;
    };
  }

  /// Crashlytics 사용자 식별자 연결
  static Future<void> setUserIdentifier(String uid) async {
    if (uid.trim().isEmpty || kIsWeb || mockMode) return;
    try {
      await FirebaseCrashlytics.instance.setUserIdentifier(uid.trim());
    } catch (e) {
      debugPrint('[CrashReporting] setUserIdentifier notice: $e');
    }
  }

  /// Crashlytics 커스텀 키 기록
  static Future<void> setCustomKey(String key, Object value) async {
    if (kIsWeb || mockMode) return;
    try {
      await FirebaseCrashlytics.instance.setCustomKey(key, value);
    } catch (_) {}
  }

  /// 치명/비치명 오류 기록 및 서버 알림 전송 (동일 오류 60초 중복 전송 방지)
  static Future<void> recordError(
    Object error,
    StackTrace? stack, {
    bool fatal = false,
    String? reason,
    bool skipCrashlytics = false,
  }) async {
    final msg = error.toString().trim();
    final stackStr = stack?.toString();

    _recentErrors.insert(
      0,
      CrashReportEntry(
        message: msg,
        fatal: fatal,
        timestamp: DateTime.now(),
        reason: reason,
        stackTrace: stackStr,
      ),
    );
    if (_recentErrors.length > 30) {
      _recentErrors.removeLast();
    }

    if (!kIsWeb && !mockMode && !skipCrashlytics) {
      try {
        await FirebaseCrashlytics.instance.recordError(
          error,
          stack,
          reason: reason,
          fatal: fatal,
        );
      } catch (e) {
        debugPrint('[CrashReporting] Crashlytics recordError notice: $e');
      }
    }

    if (mockMode) return;

    // 동일 오류 60초 내 중복 서버 전송 방지
    final dedupeKey = '$fatal:${msg.length > 80 ? msg.substring(0, 80) : msg}';
    final now = DateTime.now();
    final last = _lastSentByKey[dedupeKey];
    if (last != null && now.difference(last).inSeconds < 60) {
      return;
    }
    _lastSentByKey[dedupeKey] = now;

    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;
      final token = await user.getIdToken();
      if (token == null) return;

      final platformName = kIsWeb ? 'web' : defaultTargetPlatform.name;
      await http
          .post(
            Uri.parse('$_functionsBaseUrl/reportClientError'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({
              'data': {
                'message': msg.length > 500 ? msg.substring(0, 500) : msg,
                'stackTrace': stackStr != null && stackStr.length > 3000
                    ? stackStr.substring(0, 3000)
                    : (stackStr ?? ''),
                'platform': platformName,
                'appVersion': LegalContent.appVersion,
                'fatal': fatal,
                'context': reason ?? '',
              },
            }),
          )
          .timeout(const Duration(seconds: 6));
    } catch (e) {
      debugPrint('[CrashReporting] server report notice: $e');
    }
  }
}
