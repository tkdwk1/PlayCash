import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:flutter/foundation.dart';

/// P1-12: Firebase App Check 활성화 서비스
/// - Android: 디버그 빌드에서는 DebugProvider, 릴리즈 빌드에서는 Play Integrity 사용
/// - iOS/macOS: DebugProvider / DeviceCheck
/// - Web / 테스트 환경: ReCaptcha 키 미설정 시 앱 기동을 막지 않도록 안전하게 폴백
class AppCheckService {
  AppCheckService._();

  static bool _initialized = false;

  static Future<void> init() async {
    if (_initialized || kIsWeb) return;
    _initialized = true;

    try {
      await FirebaseAppCheck.instance.activate(
        androidProvider: kDebugMode
            ? AndroidProvider.debug
            : AndroidProvider.playIntegrity,
        appleProvider: kDebugMode
            ? AppleProvider.debug
            : AppleProvider.deviceCheck,
      );
      debugPrint('[AppCheck] 활성화 완료 (debug=$kDebugMode)');
    } catch (e) {
      debugPrint('[AppCheck] init notice: $e');
    }
  }
}
