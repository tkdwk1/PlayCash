import 'package:flutter_test/flutter_test.dart';
import 'package:playcash/config/economy.dart';
import 'package:playcash/services/remote_config_service.dart';

void main() {
  group('P1-10 Remote Config 이코노미 파라미터 원격 조정 테스트', () {
    test('기본값 맵이 Economy 상수와 일치한다', () {
      final defaults = RemoteConfigService.defaults;
      expect(defaults['daily_box_cap'], Economy.dailyBoxCap);
      expect(defaults['normal_box_min'], Economy.normalBoxMin);
      expect(defaults['normal_box_max'], Economy.normalBoxMax);
      expect(defaults['golden_drop_rate'], Economy.goldenDropRate);
      expect(defaults['ad_offer_reward'], Economy.adOfferReward);
    });

    test('유효한 원격 값만 런타임 이코노미에 반영되고, 잘못된 값은 무시된다', () {
      Economy.applyRemoteOverrides(
        dailyBoxCap: 25,
        normalBoxMin: 2,
        normalBoxMax: 5,
        goldenDropRate: 0.15,
        adOfferReward: 10,
      );
      expect(Economy.runtimeDailyBoxCap, 25);
      expect(Economy.runtimeNormalBoxMin, 2);
      expect(Economy.runtimeNormalBoxMax, 5);
      expect(Economy.runtimeGoldenDropRate, 0.15);
      expect(Economy.runtimeAdOfferReward, 10);

      // 비정상 값(0 이하, 확률 > 1, max < min)은 무시됨
      Economy.applyRemoteOverrides(
        dailyBoxCap: -1,
        normalBoxMax: 1,
        goldenDropRate: 1.5,
      );
      expect(Economy.runtimeDailyBoxCap, 25);
      expect(Economy.runtimeNormalBoxMax, 5);
      expect(Economy.runtimeGoldenDropRate, 0.15);
    });
  });
}
