import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'firebase_options.dart';
import 'repositories/repositories.dart';
import 'screens/main_shell.dart';
import 'screens/onboarding_screen.dart';
import 'services/admob_service.dart';
import 'services/analytics_service.dart';
import 'services/app_check_service.dart';
import 'services/app_update_service.dart';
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
  String? _initError;

  @override
  void initState() {
    super.initState();
    unawaited(_bootstrap());
  }

  Future<void> _ensureFirebaseInitialized() async {
    if (Firebase.apps.isNotEmpty) return;
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      ).timeout(const Duration(seconds: 10));
    } on FirebaseException catch (e) {
      if (e.code == 'duplicate-app') return;
      rethrow;
    } catch (e) {
      if (Firebase.apps.isNotEmpty || e.toString().contains('duplicate-app')) {
        return;
      }
      rethrow;
    }
  }

  Future<void> _bootstrap() async {
    if (mounted) {
      setState(() => _initError = null);
    }

    try {
      await _ensureFirebaseInitialized();
    } catch (e) {
      debugPrint('Firebase initialization error: $e');
      if (mounted) {
        setState(() => _initError = '서버 연결 초기화 실패: $e');
      }
      return;
    }

    try {
      await CrashReportingService.init().timeout(const Duration(seconds: 3));
    } catch (e) {
      debugPrint('CrashReporting init notice: $e');
    }

    final state = AppState(authRepository: FirebaseAuthRepository());
    try {
      await state.initSession().timeout(const Duration(seconds: 4));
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

    if (mounted) {
      setState(() => _state = state);
    }

    // Android 13+ 알림 권한 팝업(FCM)·AppCheck·RemoteConfig·AdMob은 첫 화면 진입 이후 백그라운드 초기화
    unawaited(Future.wait([
      AppCheckService.init(),
      RemoteConfigService.init(),
      FcmService.init(),
      AdMobService.init(),
    ]));
  }

  @override
  Widget build(BuildContext context) {
    final s = _state;
    if (s != null) {
      return PlayCashApp(state: s);
    }
    final err = _initError;
    return MaterialApp(
      title: 'PlayCash',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(dark: false),
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.sports_esports, size: 48, color: AppColors.gold),
                const SizedBox(height: 16),
                if (err == null) ...[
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
                ] else ...[
                  Text(
                    err,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.coral,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 14),
                  FilledButton(
                    onPressed: _bootstrap,
                    child: const Text('다시 시도'),
                  ),
                ],
              ],
            ),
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

class _Root extends StatefulWidget {
  const _Root();

  @override
  State<_Root> createState() => _RootState();
}

class _RootState extends State<_Root> {
  bool _updateChecked = false;
  StreamSubscription<InAppAlarmMessage>? _alarmSub;
  OverlayEntry? _alarmOverlay;
  Timer? _alarmDismissTimer;

  @override
  void initState() {
    super.initState();
    _alarmSub = FcmService.onInAppAlarm.listen(_handleInAppAlarm);
  }

  @override
  void dispose() {
    _alarmSub?.cancel();
    _removeAlarmOverlay();
    super.dispose();
  }

  void _removeAlarmOverlay() {
    _alarmDismissTimer?.cancel();
    _alarmDismissTimer = null;
    _alarmOverlay?.remove();
    _alarmOverlay = null;
  }

  void _handleInAppAlarm(InAppAlarmMessage msg) {
    if (!mounted) return;
    final s = AppScope.read(context);
    if (!s.pushEnabled) return;

    if (s.alarmVibrationEnabled) {
      unawaited(s.triggerAlarmHaptic());
    }

    if (!s.alarmPopupEnabled) return;
    _showInAppAlarmBanner(msg);
  }

  void _showInAppAlarmBanner(InAppAlarmMessage msg) {
    final overlay = Overlay.maybeOf(context);
    if (overlay == null) return;
    _removeAlarmOverlay();

    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (ctx) {
        final topPad = MediaQuery.of(ctx).padding.top + 8;
        return Positioned(
          top: topPad,
          left: 14,
          right: 14,
          child: Material(
            color: Colors.transparent,
            child: Dismissible(
              key: ValueKey('alarm_${msg.title}_${msg.body}'),
              direction: DismissDirection.up,
              onDismissed: (_) => _removeAlarmOverlay(),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: AppColors.gold.withValues(alpha: 0.45),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.18),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: AppColors.gold.withValues(alpha: 0.16),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.notifications_active_rounded,
                        color: AppColors.gold,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            msg.title,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                              color: AppColors.textPrimary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (msg.body.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              msg.body,
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ],
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: _removeAlarmOverlay,
                      icon: Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );

    _alarmOverlay = entry;
    overlay.insert(entry);
    _alarmDismissTimer = Timer(const Duration(seconds: 4), _removeAlarmOverlay);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_updateChecked) {
      _updateChecked = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(AppUpdateService.checkAndPromptUpdate(context));
        }
      });
    }
  }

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
