import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'firebase_options.dart';
import 'repositories/repositories.dart';
import 'screens/main_shell.dart';
import 'screens/onboarding_screen.dart';
import 'services/analytics_service.dart';
import 'services/app_check_service.dart';
import 'services/crash_reporting_service.dart';
import 'services/fcm_service.dart';
import 'services/remote_config_service.dart';
import 'state/app_state.dart';
import 'theme/app_theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    await Future.wait([
      CrashReportingService.init(), // P2-08: Crashlytics & 치명 오류 알림
      AppCheckService.init(),     // P1-12: App Check 무결성 검증
      RemoteConfigService.init(), // P1-10: 이코노미 파라미터 원격 동기화
      FcmService.init(),          // P1-11: FCM 푸시 토큰 & 알림 수신
    ]);
  } catch (e) {
    debugPrint('Firebase initialization: $e');
  }
  final state = AppState(authRepository: FirebaseAuthRepository());
  await state.initSession(); // 껐다 켜도 기존 계정·인증·상자 즉시 복원
  state.startResetWatcher(); // 상자 24시간 개별 소멸 · 매일 06:00 일일 미션 · 매주 수 06:00 주간 미션 자동 초기화
  if (state.onboarded) {
    final uid = state.authRepository.firebaseUid;
    if (uid != null && uid.isNotEmpty) {
      CrashReportingService.setUserIdentifier(uid);
    }
    AnalyticsService.logSessionStart(platform: state.pubgPlatform.shard);
  }
  runApp(PlayCashApp(state: state));
}

class PlayCashApp extends StatelessWidget {
  const PlayCashApp({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: state,
      child: MaterialApp(
        title: 'PlayCash',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: const _Root(),
      ),
    );
  }
}

class _Root extends StatelessWidget {
  const _Root();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 400),
      child: s.onboarded
          ? const MainShell(key: ValueKey('main'))
          : const OnboardingScreen(key: ValueKey('onboarding')),
    );
  }
}
