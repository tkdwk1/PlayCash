import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

/// P1-11: Firebase Cloud Messaging (FCM) 푸시 알림 서비스
/// - 알림 권한 요청, FCM 토큰 Firestore(`users/{uid}.fcmToken`) 동기화
/// - 포그라운드 메시지 수신 스트림 제공 (신규 매치 보상 / 2단계 정식 인증 완료 알림)
class FcmService {
  FcmService._();

  static final StreamController<RemoteMessage> _foregroundController =
      StreamController<RemoteMessage>.broadcast();

  static Stream<RemoteMessage> get onForegroundMessage =>
      _foregroundController.stream;

  static bool _initialized = false;
  static StreamSubscription<String>? _tokenRefreshSub;
  static StreamSubscription<RemoteMessage>? _onMessageSub;

  /// 앱 시작 시 1회 초기화 (테스트/미지원 환경에서도 예외를 던지지 않음)
  static Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      _onMessageSub ??= FirebaseMessaging.onMessage.listen((msg) {
        debugPrint('[FCM] Foreground message: ${msg.notification?.title}');
        _foregroundController.add(msg);
      });

      _tokenRefreshSub ??= messaging.onTokenRefresh.listen((token) {
        unawaited(_saveTokenToFirestore(token));
      });

      await syncToken();
    } catch (e) {
      debugPrint('[FCM] init notice: $e');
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
