import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 포그라운드 수신 또는 앱 설정 테스트 알림 미리보기용 모델
class InAppAlarmMessage {
  const InAppAlarmMessage({
    required this.title,
    required this.body,
    this.data = const {},
  });

  final String title;
  final String body;
  final Map<String, dynamic> data;
}

/// P1-11: Firebase Cloud Messaging (FCM) 푸시 알림 서비스
/// - 알림 권한 요청, FCM 토큰 Firestore(`users/{uid}.fcmToken`) 동기화
/// - 포그라운드 메시지 수신 스트림 및 Android 알림 채널 설정 동기화
class FcmService {
  FcmService._();

  static const MethodChannel _androidChannel =
      MethodChannel('playcash/notifications');

  static final StreamController<RemoteMessage> _foregroundController =
      StreamController<RemoteMessage>.broadcast();

  static final StreamController<InAppAlarmMessage> _inAppAlarmController =
      StreamController<InAppAlarmMessage>.broadcast();

  static Stream<RemoteMessage> get onForegroundMessage =>
      _foregroundController.stream;

  static Stream<InAppAlarmMessage> get onInAppAlarm =>
      _inAppAlarmController.stream;

  static bool _initialized = false;
  static StreamSubscription<String>? _tokenRefreshSub;
  static StreamSubscription<RemoteMessage>? _onMessageSub;

  /// 알람 팝업·진동 설정 조합에 따른 Android NotificationChannel ID 반환
  static String notificationChannelId({
    required bool popupEnabled,
    required bool vibrationEnabled,
  }) {
    if (popupEnabled && vibrationEnabled) return 'playcash_rewards_pv';
    if (popupEnabled && !vibrationEnabled) return 'playcash_rewards_p';
    if (!popupEnabled && vibrationEnabled) return 'playcash_rewards_v';
    return 'playcash_rewards_silent';
  }

  /// Android 네이티브 알림 채널 생성 보장
  static Future<void> ensureAndroidChannels() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _androidChannel.invokeMethod<bool>('ensureChannels');
    } catch (e) {
      debugPrint('[FCM] ensureAndroidChannels notice: $e');
    }
  }

  /// 테스트용 인앱 알림 발송 (알림 설정 미리보기)
  static void emitTestAlarm({
    String title = 'PlayCash 알림 미리보기',
    String body = '매치 정산 · 상자 지급 시 이렇게 알림이 표시됩니다.',
  }) {
    _inAppAlarmController.add(InAppAlarmMessage(title: title, body: body));
  }

  /// 앱 시작 시 1회 초기화 (테스트/미지원 환경에서도 예외를 던지지 않음)
  static Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    try {
      await ensureAndroidChannels();

      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      _onMessageSub ??= FirebaseMessaging.onMessage.listen((msg) {
        debugPrint('[FCM] Foreground message: ${msg.notification?.title}');
        _foregroundController.add(msg);
        final title = msg.notification?.title ??
            (msg.data['title'] as String?) ??
            'PlayCash 알림';
        final body =
            msg.notification?.body ?? (msg.data['body'] as String?) ?? '';
        _inAppAlarmController.add(
          InAppAlarmMessage(title: title, body: body, data: msg.data),
        );
      });

      _tokenRefreshSub ??= messaging.onTokenRefresh.listen((token) {
        unawaited(_saveTokenToFirestore(token));
      });

      await syncToken();
    } catch (e) {
      debugPrint('[FCM] init notice: $e');
    }
  }

  /// 유저의 알림 설정을 Firestore `users/{uid}.notificationSettings`에 동기화
  static Future<void> syncNotificationSettingsToCloud({
    required bool pushEnabled,
    required bool popupEnabled,
    required bool vibrationEnabled,
  }) async {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return;
      await FirebaseFirestore.instance.collection('users').doc(uid).set({
        'notificationSettings': {
          'pushEnabled': pushEnabled,
          'alarmPopupEnabled': popupEnabled,
          'alarmVibrationEnabled': vibrationEnabled,
          'channelId': notificationChannelId(
            popupEnabled: popupEnabled,
            vibrationEnabled: vibrationEnabled,
          ),
          'updatedAt': FieldValue.serverTimestamp(),
        },
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('[FCM] syncNotificationSettings notice: $e');
    }
  }

  /// 현재 로그인된 유저의 `users/{uid}.fcmToken` 동기화
  static Future<void> syncToken() async {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return;

      // Web 환경에서는 VAPID 키 미설정 시 getToken이 실패할 수 있으므로 안전하게 catch
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null && token.isNotEmpty) {
        await _saveTokenToFirestore(token);
      }
    } catch (e) {
      debugPrint('[FCM] syncToken notice: $e');
    }
  }

  static Future<void> _saveTokenToFirestore(String token) async {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return;
      await FirebaseFirestore.instance.collection('users').doc(uid).set({
        'fcmToken': token,
        'fcmUpdatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('[FCM] saveToken notice: $e');
    }
  }
}
