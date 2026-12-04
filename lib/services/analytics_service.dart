import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// P2-07: 클라이언트 이벤트 로깅 기록 모델
class AnalyticsEventRecord {
  const AnalyticsEventRecord({
    required this.eventName,
    required this.params,
    required this.timestamp,
  });

  final String eventName;
  final Map<String, Object?> params;
  final DateTime timestamp;
}

/// P2-07: 이벤트 로깅 서비스
/// - 상자 획득/개봉, 팝업·보상형 광고 노출/완료, 세션·리텐션 이벤트를 서버(`logAnalyticsEvent`)에 기록
/// - 테스트/비로그인 환경에서도 예외를 던지지 않고 안전하게 동작
class AnalyticsService {
  AnalyticsService._();

  static const String _functionsBaseUrl =
      'https://us-central1-playcash-app.cloudfunctions.net';

  static bool mockMode = false;
  static final List<AnalyticsEventRecord> _recentEvents = [];

  static List<AnalyticsEventRecord> get recentEvents =>
      List<AnalyticsEventRecord>.unmodifiable(_recentEvents);

  static void clearRecentEvents() => _recentEvents.clear();

  static Future<void> logSessionStart({String? platform}) => logEvent(
        'session_start',
        params: {
          if (platform != null) 'platform': platform,
        },
      );

  static Future<void> logBoxEarned({required int count, required String source}) =>
      logEvent(
        'box_earned',
        params: {'count': count, 'source': source},
      );

  static Future<void> logBoxOpened({
    required int points,
    required bool popupAd,
    required bool goldenDropped,
  }) =>
      logEvent(
        'box_opened',
        params: {
          'points': points,
          'popupAd': popupAd,
          'goldenDropped': goldenDropped,
        },
      );

  static Future<void> logGoldenBoxOpened({required int points}) => logEvent(
        'golden_box_opened',
        params: {'points': points},
      );

  static Future<void> logPopupAdShown({String placement = 'box_open'}) =>
      logEvent('popup_ad_shown', params: {'placement': placement});

  static Future<void> logBannerAdImpression({required String placement}) =>
      logEvent('banner_ad_impression', params: {'placement': placement});

  static Future<void> logRewardedAdShown({required String placement}) =>
      logEvent('rewarded_ad_shown', params: {'placement': placement});

  static Future<void> logRewardedAdCompleted({
    required String placement,
    required int rewardPoints,
  }) =>
      logEvent(
        'rewarded_ad_completed',
        params: {'placement': placement, 'rewardPoints': rewardPoints},
      );

  static Future<void> logEvent(
    String eventName, {
    Map<String, Object?> params = const {},
  }) async {
    final sanitized = <String, Object?>{};
    params.forEach((k, v) {
      if (v is double && (!v.isFinite)) return;
      if (v is String || v is num || v is bool) {
        sanitized[k] = v;
      }
    });

    _recentEvents.add(
      AnalyticsEventRecord(
        eventName: eventName,
        params: Map<String, Object?>.unmodifiable(sanitized),
        timestamp: DateTime.now(),
      ),
    );
    if (_recentEvents.length > 50) {
      _recentEvents.removeAt(0);
    }

    if (mockMode) return;

    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;
      final token = await user.getIdToken();
      if (token == null) return;

      final res = await http
          .post(
            Uri.parse('$_functionsBaseUrl/logAnalyticsEvent'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({
              'data': {
                'eventName': eventName,
                'params': sanitized,
              },
            }),
          )
          .timeout(const Duration(seconds: 6));

      if (res.statusCode != 200) {
        debugPrint(
          '[Analytics] logEvent($eventName) HTTP ${res.statusCode}: ${res.body}',
        );
      }
    } catch (e) {
      debugPrint('[Analytics] logEvent($eventName) notice: $e');
    }
  }
}
