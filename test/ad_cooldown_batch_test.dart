import 'package:flutter_test/flutter_test.dart';
import 'package:playcash/config/economy.dart';
import 'package:playcash/state/app_state.dart';

void main() {
  group('AdMob 45초 전면 광고 쿨다운 보호 & 5개 일괄 수령 검증', () {
    test('전면 광고 노출 후 45초 동안 중복 팝업이 뜨지 않고, 3회 초과 시 무료 연속 수령이 쿨다운된다', () {
      var now = DateTime.utc(2026, 12, 7, 5, 0, 0);
      final s = AppState(clock: () => now);
      s.debugAddBoxes(10);

      // 최대 3회 이내에는 반드시 1회 전면 광고가 노출된다
      var sawPopup = false;
      for (var i = 0; i < Economy.freeClaimsPerAdCycle; i++) {
        final r = s.openNormalBox();
        if (r.popupAd) {
          sawPopup = true;
          break;
        }
      }
      expect(sawPopup, isTrue);
      expect(s.isPopupAdOnCooldown, isTrue);
      expect(s.freeClaimCooldownSeconds, Economy.popupAdCooldownSeconds);

      // 45초 쿨다운 중 3회 연속 개봉: 전면 광고 중복 노출 0회 + 3회 후 무료 쿨다운 진입
      for (var i = 0; i < Economy.freeClaimsPerAdCycle; i++) {
        now = now.add(const Duration(seconds: 2));
        final r = s.openNormalBox();
        expect(r.popupAd, isFalse, reason: '45초 쿨다운 중에는 전면 광고가 중복 노출되면 안 됩니다.');
      }
      expect(s.isFreeClaimOnCooldown, isTrue);

      // 45초 경과 시 쿨다운 자동 해제
      now = now.add(const Duration(seconds: 45));
      expect(s.isPopupAdOnCooldown, isFalse);
      expect(s.isFreeClaimOnCooldown, isFalse);
    });

    test('쿨다운 중에도 보상형 광고 1회로 보급상자·플레이시간 보상 최대 5개 일괄 수령이 동작한다', () async {
      var now = DateTime.utc(2026, 12, 7, 5, 0, 0);
      final s = AppState(clock: () => now);
      s.debugAddBoxes(7);
      s.debugAddPlayMinutes(35); // 7구간 해금

      // 인위적으로 45초 쿨다운 + 3회 소진 상태 설정
      s.lastPopupAdShownAt = now;
      s.claimsSinceLastPopupAd = Economy.freeClaimsPerAdCycle;
      expect(s.isFreeClaimOnCooldown, isTrue);

      // 1. 보급상자 5개 일괄 개봉 (7 → 2개 잔여)
      expect(s.nextBatchBoxCount, 5);
      final boxRes = await s.openNormalBoxesBatchWithAdAsync();
      expect(boxRes, isNotNull);
      expect(boxRes!.count, 5);
      expect(boxRes.perItemPoints.length, 5);
      expect(
        boxRes.totalPoints,
        inInclusiveRange(5 * Economy.normalBoxMin, 5 * Economy.normalBoxMax),
      );
      expect(s.normalBoxes, 2);

      // 2. 5분 플레이시간 보상 5개 일괄 수령 (7구간 중 5구간 수령 → 2구간 잔여)
      expect(s.nextBatchPlayStepCount, 5);
      final playRes = await s.claimPlaytimeStepsBatchWithAdAsync();
      expect(playRes, isNotNull);
      expect(playRes!.count, 5);
      expect(playRes.perItemPoints.length, 5);
      expect(s.claimablePlayRewardCount, 2);
      expect(s.claimedPlaySteps.length, 5);
    });
  });
}
