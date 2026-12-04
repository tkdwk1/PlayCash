import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playcash/config/economy.dart';
import 'package:playcash/services/admob_service.dart';
import 'package:playcash/widgets/ad_banner_bar.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    AdMobService.resetForTesting();
    AdMobService.mockMode = false;
    AdMobService.fallbackToDemoOnNoFill = true;
    debugDefaultTargetPlatformOverride = null;
  });

  tearDown(() {
    AdMobService.resetForTesting();
    debugDefaultTargetPlatformOverride = null;
  });

  group('P2-02 · P2-03 AdMobService 및 광고 정책 검증', () {
    test('상용 ID 미주입 시 플랫폼별 Google 공식 테스트 광고 단위 ID를 반환한다', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      expect(
        AdMobService.bannerUnitId,
        AdMobService.testAndroidBannerUnitId,
      );
      expect(
        AdMobService.interstitialUnitId,
        AdMobService.testAndroidInterstitialUnitId,
      );
      expect(
        AdMobService.rewardedUnitId,
        AdMobService.testAndroidRewardedUnitId,
      );
      expect(AdMobService.isUsingTestAds, isTrue);

      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      expect(
        AdMobService.bannerUnitId,
        AdMobService.testIosBannerUnitId,
      );
      expect(
        AdMobService.interstitialUnitId,
        AdMobService.testIosInterstitialUnitId,
      );
      expect(
        AdMobService.rewardedUnitId,
        AdMobService.testIosRewardedUnitId,
      );
      expect(AdMobService.isUsingTestAds, isTrue);
      debugDefaultTargetPlatformOverride = null;
    });

    test('P2-03: 전면 광고 노출 후 최소 쿨다운(45초) 이내에는 연속 노출이 차단된다', () async {
      final t0 = DateTime(2026, 12, 4, 12, 0, 0);
      expect(AdMobService.canShowInterstitialNow(now: t0), isTrue);

      AdMobService.markInterstitialShown(at: t0);

      // 10초 뒤에는 쿨다운 차단
      expect(
        AdMobService.canShowInterstitialNow(
          now: t0.add(const Duration(seconds: 10)),
        ),
        isFalse,
      );
      expect(
        await AdMobService.showInterstitial(),
        InterstitialShowStatus.skippedCooldown,
      );

      // 45초(popupAdCooldownSeconds) 경과 후에는 다시 노출 허용
      expect(
        AdMobService.canShowInterstitialNow(
          now: t0.add(
            const Duration(seconds: Economy.popupAdCooldownSeconds),
          ),
        ),
        isTrue,
      );
    });

    test('테스트 바인딩 환경에서는 네이티브 호출 없이 안전하게 fallbackNeeded를 반환한다', () async {
      expect(AdMobService.isNativeSupported, isFalse);
      expect(
        await AdMobService.showInterstitial(),
        InterstitialShowStatus.fallbackNeeded,
      );
      expect(
        await AdMobService.showRewarded(placement: 'golden_box'),
        RewardedShowStatus.fallbackNeeded,
      );
    });

    testWidgets('AdBannerBar는 테스트 환경에서 안전하게 데모 배너를 렌더링한다', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SizedBox.expand(),
            bottomNavigationBar: AdBannerBar(placement: 'home_bottom'),
          ),
        ),
      );
      expect(
        find.byKey(const ValueKey('demo_banner_home_bottom')),
        findsOneWidget,
      );
      expect(find.text('PlayCash 파트너 배너 광고 영역'), findsOneWidget);
    });
  });
}
