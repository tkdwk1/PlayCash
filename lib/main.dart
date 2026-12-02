import 'dart:async';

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
    ).timeout(const Duration(seconds: 4));
    await CrashReportingService.init().timeout(const Duration(seconds: 2));
  } catch (e) {
    debugPrint('Firebase initialization: $e');
  }

  final state = AppState(authRepository: FirebaseAuthRepository());
  try {
    await state.initSession().timeout(const Duration(seconds: 3));
  } catch (e) {
    debugPrint('initSession timeout/notice: $e');
  }
  state.startResetWatcher(); // 상자 24시간 개별 소멸 · 매일 06:00 일일 미션 · 매주 수 06:00 주간 미션 자동 초기화
  if (state.onboarded) {
    final uid = state.authRepository.firebaseUid;
    if (uid != null && uid.isNotEmpty) {
      unawaited(CrashReportingService.setUserIdentifier(uid));
    }
    unawaited(AnalyticsService.logSessionStart(platform: state.pubgPlatform.shard));
  }

  runApp(PlayCashApp(state: state));

  // Android 13+ 알림 권한 팝업(FCM)·AppCheck·RemoteConfig가 첫 화면 진입(스플래시)을 막지 않도록 UI 렌더링 이후 비동기 초기화
  unawaited(Future.wait([
    AppCheckService.init(),
    RemoteConfigService.init(),
    FcmService.init(),
  ]));
}

class PlayCashApp extends StatelessWidget {
  const PlayCashApp({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: state,
      child: AnimatedBuilder(
        animation: state,
        builder: (context, _) {
          AppColors.setDarkMode(state.isDarkMode);
          return MaterialApp(
            title: 'PlayCash',
            debugShowCheckedModeBanner: false,
            theme: buildTheme(dark: state.isDarkMode),
            home: const _Root(),
          );
        },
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
