import 'package:flutter_test/flutter_test.dart';
import 'package:playcash/services/admin_service.dart';
import 'package:playcash/services/analytics_service.dart';

void main() {
  group('P2-07 이벤트 로깅 & 이코노미 지표 테스트', () {
    setUp(() {
      AnalyticsService.mockMode = true;
      AnalyticsService.clearRecentEvents();
    });

    tearDown(() {
      AnalyticsService.mockMode = false;
      AnalyticsService.clearRecentEvents();
    });

    test('상자 획득·개봉·광고·세션 이벤트가 버퍼에 순서대로 기록된다', () async {
      await AnalyticsService.logSessionStart(platform: 'steam');
      await AnalyticsService.logBoxEarned(count: 2, source: 'match_survival');
      await AnalyticsService.logBoxOpened(
        points: 7,
        popupAd: true,
        goldenDropped: false,
      );
      await AnalyticsService.logPopupAdShown();
      await AnalyticsService.logRewardedAdShown(placement: 'golden_box');
      await AnalyticsService.logRewardedAdCompleted(
        placement: 'golden_box',
        rewardPoints: 15,
      );
      await AnalyticsService.logEvent(
        'retention_ping',
        params: {'badNaN': double.nan, 'badInf': double.infinity, 'ok': true},
      );

      final events = AnalyticsService.recentEvents;
      expect(events.length, 7);
      expect(events[0].eventName, 'session_start');
      expect(events[0].params['platform'], 'steam');
      expect(events[1].eventName, 'box_earned');
      expect(events[2].eventName, 'box_opened');
      expect(events[3].eventName, 'popup_ad_shown');
      expect(events[4].eventName, 'rewarded_ad_shown');
      expect(events[5].eventName, 'rewarded_ad_completed');
      expect(events[6].params.containsKey('badNaN'), isFalse);
      expect(events[6].params.containsKey('badInf'), isFalse);
      expect(events[6].params['ok'], isTrue);
    });

    test('AdminEconomySummary.fromJson이 지급액·추정 광고수익·지급률을 정확히 파싱한다', () {
      final summary = AdminEconomySummary.fromJson({
        'days': 7,
        'totals': {
          'activeUsers': 10,
          'boxesEarned': 50,
          'boxesOpened': 40,
          'goldenBoxesOpened': 4,
          'pointsAwarded': 300,
          'popupAdsShown': 15,
          'rewardedAdsCompleted': 30,
          'estimatedAdRevenueKrw': 660,
          'payoutPerUser': 30.0,
          'adRevenuePerUser': 66.0,
          'payoutRatioPct': 45.5,
        },
      });

      expect(summary.days, 7);
      expect(summary.activeUsers, 10);
      expect(summary.pointsAwarded, 300);
      expect(summary.estimatedAdRevenueKrw, 660);
      expect(summary.payoutRatioPct, 45.5);
    });
  });
}
