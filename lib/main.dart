import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'firebase_options.dart';
import 'screens/main_shell.dart';
import 'screens/onboarding_screen.dart';
import 'services/analytics_service.dart';
import 'services/app_check_service.dart';
import 'services/crash_reporting_service.dart';
import 'services/fcm_service.dart';
import 'services/remote_config_service.dart';
import 'state/app_state.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const _BootstrapApp());
}

/// Android/iOS 런치 로고에서 멈추는 현상을 원천 차단하기 위해
/// 첫 프레임을 즉시(0ms) 렌더링한 뒤 Firebase·세션을 비동기로 초기화한다.
class _BootstrapApp extends StatefulWidget {
  const _BootstrapApp();

  @override
  State<_BootstrapApp> createState() => _BootstrapAppState();
}

class _BootstrapAppState extends State<_BootstrapApp> {
  AppState? _state;
  Timer? _fallbackTimer;

  @override
  void initState() {
    super.initState();
    _fallbackTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && _state == null) {
        final fallback = AppState();
        fallback.startResetWatcher();
        setState(() => _state = fallback);
      }
    });
    unawaited(_bootstrap());
  }

  @override
  void dispose() {
    _fallbackTimer?.cancel();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    AppState? state;
    try {
      try {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        ).timeout(const Duration(seconds: 3));
        await CrashReportingService.init().timeout(const Duration(seconds: 2));
      } catch (e) {
        debugPrint('Firebase initialization: $e');
      }

      state = AppState();
      try {
        await state.initSession().timeout(const Duration(seconds: 3));
      } catch (e) {
        debugPrint('initSession timeout/notice: $e');
      }
      state.startResetWatcher(); // 상자 24시간 개별 소멸 · 매일 06:00 일일 미션 · 매주 수 06:00 주간 미션 자동 초기화
      if (state.onboarded) {
        try {
          final uid = state.authRepository.firebaseUid;
          if (uid != null && uid.isNotEmpty) {
            unawaited(CrashReportingService.setUserIdentifier(uid));
          }
          unawaited(
            AnalyticsService.logSessionStart(platform: state.pubgPlatform.shard),
          );
        } catch (e) {
          debugPrint('post-init notice: $e');
        }
      }
    } catch (e) {
      debugPrint('Bootstrap fatal fallback: $e');
      state ??= AppState()..startResetWatcher();
    } finally {
      _fallbackTimer?.cancel();
      if (mounted && _state == null) {
        setState(() => _state = state ?? (AppState()..startResetWatcher()));
      }
    }

    // Android 13+ 알림 권한 팝업(FCM)·AppCheck·RemoteConfig는 첫 화면 진입 이후 백그라운드 초기화
    unawaited(Future.wait([
      AppCheckService.init(),
      RemoteConfigService.init(),
      FcmService.init(),
    ]));
  }

  @override
  Widget build(BuildContext context) {
    final s = _state;
    if (s != null) {
      return PlayCashApp(state: s);
    }
    return MaterialApp(
      title: 'PlayCash',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(dark: false),
      home: Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.sports_esports, size: 48, color: AppColors.gold),
              const SizedBox(height: 16),
              CircularProgressIndicator(color: AppColors.gold),
              const SizedBox(height: 12),
              Text(
                'PlayCash 준비 중...',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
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
