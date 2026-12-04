import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../config/economy.dart';

/// 전면 광고 노출 결과
enum InterstitialShowStatus {
  /// 실제 AdMob 전면 광고가 노출되고 닫힘
  shown,

  /// 최소 노출 간격(쿨다운) 이내여서 AdMob 정책 보호를 위해 건너뜀
  skippedCooldown,

  /// 미지원 플랫폼(Web/Desktop/Test) 또는 광고 재고 부족으로 모의 다이얼로그 폴백 필요
  fallbackNeeded,
}

/// 보상형 광고 노출 결과
enum RewardedShowStatus {
  /// 실제 AdMob 보상형 광고 시청 완료 (`onUserEarnedReward` 수신)
  rewarded,

  /// 유저가 광고 시청 완료 전에 중도 이탈/닫기 (보상 미지급)
  dismissedWithoutReward,

  /// 미지원 플랫폼(Web/Desktop/Test) 또는 광고 재고 부족으로 모의 페이지 폴백 필요
  fallbackNeeded,
}

/// P2-02 · P2-03: Google AdMob 실제 광고 SDK 연동 서비스
/// - 기본값으로 Google 공식 테스트 광고 단위 ID 탑재 (`--dart-define-from-file=.env.json`으로 상용 ID 즉시 주입 가능)
/// - 전면 광고(`InterstitialAd`) 및 보상형 동영상 광고(`RewardedAd`) 사전 로드 & 자동 재로드
/// - 보상형 광고 SSV(`ServerSideVerificationOptions`) 유저 UID/placement 자동 주입
/// - P2-03 정책 준수: 전면 광고 최소 간격 쿨다운(`Economy.popupAdCooldownSeconds`) 및 완주 시에만 보상 지급
class AdMobService {
  AdMobService._();

  // Google 공식 테스트 광고 단위 ID (상용 ID 미주입 시 안전하게 테스트 광고 노출)
  static const String testAndroidBannerUnitId =
      'ca-app-pub-3940256099942544/6300978111';
  static const String testIosBannerUnitId =
      'ca-app-pub-3940256099942544/2934735716';
  static const String testAndroidInterstitialUnitId =
      'ca-app-pub-3940256099942544/1033173712';
  static const String testIosInterstitialUnitId =
      'ca-app-pub-3940256099942544/4411468910';
  static const String testAndroidRewardedUnitId =
      'ca-app-pub-3940256099942544/5224354917';
  static const String testIosRewardedUnitId =
      'ca-app-pub-3940256099942544/1712485313';

  static const String _envAndroidBanner = String.fromEnvironment(
    'ADMOB_ANDROID_BANNER_ID',
  );
  static const String _envIosBanner = String.fromEnvironment(
    'ADMOB_IOS_BANNER_ID',
  );
  static const String _envAndroidInterstitial = String.fromEnvironment(
    'ADMOB_ANDROID_INTERSTITIAL_ID',
  );
  static const String _envIosInterstitial = String.fromEnvironment(
    'ADMOB_IOS_INTERSTITIAL_ID',
  );
  static const String _envAndroidRewarded = String.fromEnvironment(
    'ADMOB_ANDROID_REWARDED_ID',
  );
  static const String _envIosRewarded = String.fromEnvironment(
    'ADMOB_IOS_REWARDED_ID',
  );

  /// 테스트/데모 강제 모드 (단위 테스트에서 제어 가능)
  static bool mockMode = false;

  /// 광고 재고 부족(No-Fill)/오프라인 시 데모 광고 화면으로 폴백할지 여부 (알파 테스트 기본 true)
  static bool fallbackToDemoOnNoFill = true;

  static bool _initialized = false;
  static Future<void>? _initFuture;
  static bool _loadingInterstitial = false;
  static bool _loadingRewarded = false;

  static InterstitialAd? _interstitialAd;
  static RewardedAd? _rewardedAd;
  static Completer<bool>? _rewardedLoadCompleter;

  static DateTime? _lastInterstitialShownAt;

  static bool get isInitialized => _initialized;

  /// 현재 플랫폼 기준 배너 광고 단위 ID
  static String get bannerUnitId {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      return _envIosBanner.isNotEmpty ? _envIosBanner : testIosBannerUnitId;
    }
    return _envAndroidBanner.isNotEmpty
        ? _envAndroidBanner
        : testAndroidBannerUnitId;
  }

  /// 현재 플랫폼 기준 전면 광고 단위 ID
  static String get interstitialUnitId {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      return _envIosInterstitial.isNotEmpty
          ? _envIosInterstitial
          : testIosInterstitialUnitId;
    }
    return _envAndroidInterstitial.isNotEmpty
        ? _envAndroidInterstitial
        : testAndroidInterstitialUnitId;
  }

  /// 현재 플랫폼 기준 보상형 광고 단위 ID
  static String get rewardedUnitId {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      return _envIosRewarded.isNotEmpty
          ? _envIosRewarded
          : testIosRewardedUnitId;
    }
    return _envAndroidRewarded.isNotEmpty
        ? _envAndroidRewarded
        : testAndroidRewardedUnitId;
  }

  /// 현재 테스트 광고 단위 ID를 사용 중인지 여부
  static bool get isUsingTestAds =>
      bannerUnitId.startsWith('ca-app-pub-3940256099942544/') ||
      interstitialUnitId.startsWith('ca-app-pub-3940256099942544/') ||
      rewardedUnitId.startsWith('ca-app-pub-3940256099942544/');

  static bool get _isFlutterTestBinding {
    try {
      final name = WidgetsBinding.instance.runtimeType.toString();
      return name.contains('TestWidgetsFlutterBinding') ||
          name.contains('AutomatedTestWidgetsFlutterBinding') ||
          name.contains('LiveTestWidgetsFlutterBinding');
    } catch (_) {
      return false;
    }
  }

  /// 실제 네이티브 AdMob SDK 호출 가능 환경인지 확인 (Android / iOS 실기기·에뮬레이터)
  static bool get isNativeSupported {
    if (mockMode || kIsWeb || _isFlutterTestBinding) return false;
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
  }

  /// P2-03: 전면 광고 최소 간격 쿨다운 통과 여부 확인
  static bool canShowInterstitialNow({DateTime? now}) {
    final last = _lastInterstitialShownAt;
    if (last == null) return true;
    final current = now ?? DateTime.now();
    return current.difference(last).inSeconds >= Economy.popupAdCooldownSeconds;
  }

  /// 테스트용 상태 초기화
  @visibleForTesting
  static void resetForTesting() {
    _lastInterstitialShownAt = null;
    _interstitialAd?.dispose();
    _interstitialAd = null;
    _rewardedAd?.dispose();
    _rewardedAd = null;
    _loadingInterstitial = false;
    _loadingRewarded = false;
  }

  /// 전면 광고 노출 시각 수동 기록 (모의 팝업 광고 포함 동일 쿨다운 적용)
  static void markInterstitialShown({DateTime? at}) {
    _lastInterstitialShownAt = at ?? DateTime.now();
  }

  /// 앱 시작 후 백그라운드 비동기 초기화 & 첫 광고 사전 로드
  static Future<void> init() {
    if (_initialized || !isNativeSupported) return Future.value();
    return _initFuture ??= _performInit();
  }

  static Future<void> _performInit() async {
    try {
      await MobileAds.instance.initialize();
      await MobileAds.instance.updateRequestConfiguration(
        RequestConfiguration(
          maxAdContentRating: MaxAdContentRating.pg,
        ),
      );
      _initialized = true;
      preloadInterstitial();
      preloadRewarded();
      debugPrint(
        '[AdMob] initialized (testAds=$isUsingTestAds, banner=$bannerUnitId, interstitial=$interstitialUnitId)',
      );
    } catch (e) {
      _initFuture = null;
      debugPrint('[AdMob] init notice: $e');
    }
  }

  /// 전면 광고 사전 로드
  static void preloadInterstitial() {
    if (!_initialized || !isNativeSupported) return;
    if (_interstitialAd != null || _loadingInterstitial) return;
    _loadingInterstitial = true;

    InterstitialAd.load(
      adUnitId: interstitialUnitId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _loadingInterstitial = false;
          _interstitialAd = ad;
          ad.setImmersiveMode(true);
        },
        onAdFailedToLoad: (err) {
          _loadingInterstitial = false;
          _interstitialAd = null;
          debugPrint('[AdMob] Interstitial load notice: ${err.message}');
        },
      ),
    );
  }

  /// 보상형 광고 사전 로드
  static Future<bool> preloadRewarded() {
    if (!_initialized || !isNativeSupported) return Future.value(false);
    if (_rewardedAd != null) return Future.value(true);
    if (_loadingRewarded && _rewardedLoadCompleter != null) {
      return _rewardedLoadCompleter!.future;
    }

    _loadingRewarded = true;
    final completer = Completer<bool>();
    _rewardedLoadCompleter = completer;

    RewardedAd.load(
      adUnitId: rewardedUnitId,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          _loadingRewarded = false;
          _rewardedAd = ad;
          ad.setImmersiveMode(true);
          if (!completer.isCompleted) completer.complete(true);
        },
        onAdFailedToLoad: (err) {
          _loadingRewarded = false;
          _rewardedAd = null;
          debugPrint('[AdMob] Rewarded load notice: ${err.message}');
          if (!completer.isCompleted) completer.complete(false);
        },
      ),
    );

    return completer.future;
  }

  /// 전면(팝업) 광고 표시
  static Future<InterstitialShowStatus> showInterstitial() async {
    if (!canShowInterstitialNow()) {
      debugPrint('[AdMob] Interstitial skipped due to cooldown policy');
      return InterstitialShowStatus.skippedCooldown;
    }

    if (!_initialized || !isNativeSupported) {
      return InterstitialShowStatus.fallbackNeeded;
    }

    final ad = _interstitialAd;
    if (ad == null) {
      preloadInterstitial();
      return InterstitialShowStatus.fallbackNeeded;
    }

    _interstitialAd = null;
    final completer = Completer<InterstitialShowStatus>();

    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (_) {
        markInterstitialShown();
      },
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        preloadInterstitial();
        if (!completer.isCompleted) {
          completer.complete(InterstitialShowStatus.shown);
        }
      },
      onAdFailedToShowFullScreenContent: (ad, err) {
        debugPrint('[AdMob] Interstitial show error: ${err.message}');
        ad.dispose();
        preloadInterstitial();
        if (!completer.isCompleted) {
          completer.complete(InterstitialShowStatus.fallbackNeeded);
        }
      },
    );

    try {
      await ad.show();
    } catch (e) {
      ad.dispose();
      preloadInterstitial();
      if (!completer.isCompleted) {
        completer.complete(InterstitialShowStatus.fallbackNeeded);
      }
    }
    return completer.future;
  }

  /// 보상형 동영상 광고 표시 (SSV userId/placement 설정 및 완주 시에만 rewarded 반환)
  static Future<RewardedShowStatus> showRewarded({
    String placement = 'rewarded',
    String? userId,
  }) async {
    if (!_initialized || !isNativeSupported) {
      return RewardedShowStatus.fallbackNeeded;
    }

    if (_rewardedAd == null) {
      await preloadRewarded().timeout(
        const Duration(milliseconds: 3500),
        onTimeout: () => false,
      );
    }

    final ad = _rewardedAd;
    if (ad == null) {
      preloadRewarded();
      return RewardedShowStatus.fallbackNeeded;
    }

    _rewardedAd = null;
    final uid = userId ?? _safeCurrentUid();
    if (uid != null && uid.isNotEmpty) {
      try {
        await ad.setServerSideOptions(
          ServerSideVerificationOptions(
            userId: uid,
            customData: placement,
          ),
        );
      } catch (e) {
        debugPrint('[AdMob] setServerSideOptions notice: $e');
      }
    }

    var earnedReward = false;
    final completer = Completer<RewardedShowStatus>();

    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        preloadRewarded();
        if (!completer.isCompleted) {
          completer.complete(
            earnedReward
                ? RewardedShowStatus.rewarded
                : RewardedShowStatus.dismissedWithoutReward,
          );
        }
      },
      onAdFailedToShowFullScreenContent: (ad, err) {
        debugPrint('[AdMob] Rewarded show error: ${err.message}');
        ad.dispose();
        preloadRewarded();
        if (!completer.isCompleted) {
          completer.complete(RewardedShowStatus.fallbackNeeded);
        }
      },
    );

    try {
      await ad.show(
        onUserEarnedReward: (_, reward) {
          earnedReward = true;
          debugPrint(
            '[AdMob] Earned reward ($placement): ${reward.amount} ${reward.type}',
          );
        },
      );
    } catch (e) {
      ad.dispose();
      preloadRewarded();
      if (!completer.isCompleted) {
        completer.complete(RewardedShowStatus.fallbackNeeded);
      }
    }

    return completer.future;
  }

  static String? _safeCurrentUid() {
    try {
      return FirebaseAuth.instance.currentUser?.uid;
    } catch (_) {
      return null;
    }
  }
}
