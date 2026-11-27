import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';

import '../config/economy.dart';

/// P1-10: Firebase Remote Config 기반 이코노미 파라미터 원격 조정 서비스
/// - 앱 배포 없이 서버에서 상자 한도, 포인트 범위, 황금상자 드롭률, 광고 보상을 실시간 조정
/// - 네트워크/테스트 환경에서 실패해도 [Economy] 기본값으로 안전하게 폴백
class RemoteConfigService {
  RemoteConfigService._();

  static bool _initialized = false;

  static Map<String, Object> get defaults => {
        'daily_box_cap': Economy.dailyBoxCap,
        'minutes_per_box': Economy.minutesPerBox,
        'normal_box_min': Economy.normalBoxMin,
        'normal_box_max': Economy.normalBoxMax,
        'golden_drop_rate': Economy.goldenDropRate,
        'golden_box_min': Economy.goldenBoxMin,
        'golden_box_max': Economy.goldenBoxMax,
        'popup_ad_chance': Economy.popupAdChance,
        'ad_offer_chance': Economy.adOfferChance,
        'ad_offer_reward': Economy.adOfferReward,
        'party_booster_multiplier': Economy.partyBoosterMultiplier,
      };

  /// 앱 시작 시 1회 초기화 및 원격 값 반영
  static Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    try {
      final rc = FirebaseRemoteConfig.instance;
      await rc.setConfigSettings(RemoteConfigSettings(
        fetchTimeout: const Duration(seconds: 5),
        minimumFetchInterval: kDebugMode
            ? const Duration(minutes: 1)
            : const Duration(hours: 1),
      ));
      await rc.setDefaults(defaults);
      await rc.fetchAndActivate();

      Economy.applyRemoteOverrides(
        dailyBoxCap: rc.getInt('daily_box_cap'),
        minutesPerBox: rc.getInt('minutes_per_box'),
        normalBoxMin: rc.getInt('normal_box_min'),
        normalBoxMax: rc.getInt('normal_box_max'),
        goldenDropRate: rc.getDouble('golden_drop_rate'),
        goldenBoxMin: rc.getInt('golden_box_min'),
        goldenBoxMax: rc.getInt('golden_box_max'),
        popupAdChance: rc.getDouble('popup_ad_chance'),
        adOfferChance: rc.getDouble('ad_offer_chance'),
        adOfferReward: rc.getInt('ad_offer_reward'),
        partyBoosterMultiplier: rc.getInt('party_booster_multiplier'),
      );
      debugPrint('[RemoteConfig] 이코노미 파라미터 동기화 완료');
    } catch (e) {
      debugPrint('[RemoteConfig] init notice (기본값 유지): $e');
    }
  }
}
