import 'package:flutter_test/flutter_test.dart';
import 'package:playcash/config/economy.dart';
import 'package:playcash/models/models.dart';
import 'package:playcash/state/app_state.dart';
import 'package:playcash/utils/reset_cycle.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// KST 벽시계 시각 → 실제 UTC 시점
DateTime kst(int y, int m, int d, [int h = 0, int min = 0]) =>
    DateTime.utc(y, m, d, h, min).subtract(Economy.resetTimeZoneOffset);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});
  // 2026-11-23: 월, 11-24: 화, 11-25: 수, 11-26: 목
  group('ResetCycle (KST 06:00 기준)', () {
    test('06:00 이후는 당일 06:00, 이전은 전날 06:00 이 일일 주기 시작', () {
      expect(ResetCycle.dailyPeriodStart(kst(2026, 11, 23, 13)), kst(2026, 11, 23, 6));
      expect(ResetCycle.dailyPeriodStart(kst(2026, 11, 23, 5, 59)), kst(2026, 11, 22, 6));
      expect(ResetCycle.nextDailyReset(kst(2026, 11, 23, 13)), kst(2026, 11, 24, 6));
    });

    test('주간 주기는 수요일 06:00 시작 (수요일 06:00 이전은 지난주)', () {
      expect(ResetCycle.weeklyPeriodStart(kst(2026, 11, 25, 13)), kst(2026, 11, 25, 6));
      expect(ResetCycle.weeklyPeriodStart(kst(2026, 11, 25, 5)), kst(2026, 11, 18, 6));
      expect(ResetCycle.weeklyPeriodStart(kst(2026, 12, 1, 23)), kst(2026, 11, 25, 6));
      expect(ResetCycle.nextWeeklyReset(kst(2026, 11, 26, 10)), kst(2026, 12, 2, 6));
      expect(ResetCycle.weeklyLabel, '매주 수요일 오전 6시');
    });
  });

  group('상자 24시간 개별 유효기간 & 미션 초기화', () {
    late DateTime now;
    late AppState s;

    setUp(() {
      now = kst(2026, 11, 26, 22); // 목요일 22:00
      s = AppState(clock: () => now);
    });

    test('상자는 06:00 일일 초기화에 소멸하지 않고, 받은 시점부터 24시간 뒤 개별 소멸한다', () {
      // 목요일 22:00에 3개 획득 (만료: 금요일 22:00)
      s.debugAddBoxes(3);
      expect(s.normalBoxes, 3);
      expect(s.boxesExpiringNext, 3);

      // 금요일 04:00에 2개 추가 획득 (만료: 토요일 04:00)
      now = kst(2026, 11, 27, 4, 0);
      s.debugAddBoxes(2);
      expect(s.normalBoxes, 5);
      expect(s.boxesExpiringNext, 3);

      // 금요일 06:00 일일 초기화 → 일일 상자 한도는 리셋되지만 보유 상자 5개는 그대로 유지
      now = kst(2026, 11, 27, 6, 0);
      expect(s.refreshResets(), isTrue);
      expect(s.normalBoxes, 5);
      expect(s.todayBoxesEarned, 0);
      expect(s.remainingDailyBoxes, Economy.dailyBoxCap);

      // 금요일 21:59 → 아직 3개 만료 전 (총 5개 유지)
      now = kst(2026, 11, 27, 21, 59);
      expect(s.refreshResets(), isFalse);
      expect(s.normalBoxes, 5);

      // 금요일 22:00 → 먼저 받은 3개만 24시간 경과로 개별 소멸, 나중에 받은 2개는 유지
      now = kst(2026, 11, 27, 22, 0);
      expect(s.refreshResets(), isTrue);
      expect(s.normalBoxes, 2);
      expect(s.lastExpiredBoxes, 3);
      expect(s.boxesExpiringNext, 2);

      // 토요일 04:00 → 나머지 2개도 24시간 경과로 소멸
      now = kst(2026, 11, 28, 4, 0);
      expect(s.refreshResets(), isTrue);
      expect(s.normalBoxes, 0);
      expect(s.lastExpiredBoxes, 2);
    });

    test('상자 개봉 시 가장 먼저 받은(오래된) 상자부터 먼저 소모된다', () {
      s.debugAddBoxes(2); // 목 22:00 획득 (만료: 금 22:00)
      now = kst(2026, 11, 27, 2, 0);
      s.debugAddBoxes(1); // 금 02:00 획득 (만료: 토 02:00)

      // 2개를 개봉하면 목 22:00에 받은 2개가 먼저 소모됨
      s.openNormalBox();
      s.openNormalBox();
      expect(s.normalBoxes, 1);

      // 금 22:00이 지나도 남아있는 1개는 금 02:00에 받은 상자이므로 소멸하지 않음
      now = kst(2026, 11, 27, 22, 30);
      s.refreshResets();
      expect(s.normalBoxes, 1);
    });

    test('상자 목록에서 특정 상자를 골라 열면 해당 소멸 시각의 상자만 소모된다', () {
      s.debugAddBoxes(1); // 목 22:00 획득 (만료: 금 22:00)
      now = kst(2026, 11, 27, 2, 0);
      s.debugAddBoxes(1); // 금 02:00 획득 (만료: 토 02:00)

      final list = s.normalBoxExpiryList;
      expect(list.length, 2);
      expect(list.first.isBefore(list.last), isTrue); // 소멸 빠른 순 정렬

      // 나중에 소멸하는 상자를 골라서 개봉
      s.openNormalBox(expiry: list.last);
      expect(s.normalBoxExpiryList, [list.first]);
    });

    test('남은 유효기간이 3시간 이하인 상자만 "곧 소멸"로 집계된다', () {
      s.debugAddBoxes(2); // 만료: 금 22:00
      expect(s.boxesExpiringSoon, 0);

      now = kst(2026, 11, 27, 18, 59); // 3시간 1분 남음
      expect(s.boxesExpiringSoon, 0);

      now = kst(2026, 11, 27, 19, 0); // 정확히 3시간 남음
      expect(s.boxesExpiringSoon, 2);
    });

    test('일일 미션은 매일 06:00 에 초기화되고 받지 않은 보상은 만료된다', () {
      s.debugCompleteAllMissions();
      final mission = s.dailyMissions.first;
      now = kst(2026, 11, 27, 6, 1);
      expect(s.claimMission(mission), 0);
      expect(s.dailyMissions.every((m) => m.progress == 0), isTrue);
      expect(s.normalBoxes, 0);
    });

    test('주간 미션은 일일 초기화 때 유지되고, 수요일 06:00 에 초기화된다', () {
      s.debugCompleteWeeklyMissions();
      expect(s.claimableBoxesFor(MissionPeriod.weekly), Economy.weeklyMissionTotalBoxes);

      now = kst(2026, 12, 1, 23); // 화요일 밤 — 일일 초기화만 여러 번 발생
      s.refreshResets();
      expect(s.claimableBoxesFor(MissionPeriod.weekly), Economy.weeklyMissionTotalBoxes);

      now = kst(2026, 12, 2, 6); // 수요일 06:00
      s.refreshResets();
      expect(s.claimableBoxesFor(MissionPeriod.weekly), 0);
      expect(s.weeklyMissions.every((m) => m.progress == 0), isTrue);
    });

    test('주간 미션 보상 수령 시 상자가 지급되고 오늘 및 주간 수령량이 집계된다', () {
      s.debugCompleteWeeklyMissions();
      final granted = s.claimAllMissions(period: MissionPeriod.weekly);
      expect(granted, Economy.weeklyMissionTotalBoxes);
      expect(s.weekMissionBoxesEarned, Economy.weeklyMissionTotalBoxes);
      expect(s.todayMissionBoxesEarned, Economy.weeklyMissionTotalBoxes);
      expect(s.normalBoxes, Economy.weeklyMissionTotalBoxes);
    });

    test('주간 5일 플레이는 06:00 기준 서로 다른 날만 집계된다', () {
      int playDays() =>
          s.weeklyMissions.firstWhere((m) => m.id == 'w_play_days_5').progress;

      s.sessionMinutes = 30;
      s.endGame();
      s.sessionMinutes = 30;
      s.endGame(); // 같은 날 두 번째 매치
      expect(playDays(), 1);
      expect(s.weeklyMissions.firstWhere((m) => m.id == 'w_survive_600m').progress, 60);

      now = kst(2026, 11, 27, 2); // 자정은 지났지만 06:00 전 → 같은 일일 주기
      s.sessionMinutes = 30;
      s.endGame();
      expect(playDays(), 1);

      now = kst(2026, 11, 27, 7); // 06:00 이후 → 새로운 날
      s.sessionMinutes = 30;
      s.endGame();
      expect(playDays(), 2);
    });

    test('일일 미션 올클리어는 하루 1회만 주간 진행도에 반영된다', () {
      int clears() =>
          s.weeklyMissions.firstWhere((m) => m.id == 'w_daily_clear_3').progress;
      s.debugCompleteAllMissions();
      s.debugCompleteAllMissions();
      expect(clears(), 1);
      now = kst(2026, 11, 27, 6, 30);
      s.refreshResets();
      s.debugCompleteAllMissions();
      expect(clears(), 2);
    });

    test('출석은 06:00 기준으로 하루를 판정하고 연속 출석이 이어진다', () {
      final r1 = s.spinDailyAttendanceRoulette(); // 목 22:00
      s.applyDailyAttendanceResult(r1);
      expect(s.attendedToday, isTrue);

      now = kst(2026, 11, 27, 3); // 금 03:00 — 아직 목요일 주기
      expect(s.attendedToday, isTrue);

      now = kst(2026, 11, 27, 7); // 금 07:00 — 새 주기
      s.refreshResets();
      expect(s.attendedToday, isFalse);
      final r2 = s.spinDailyAttendanceRoulette();
      expect(r2.streak, 2);
    });
  });

  group('캐주얼 모드 5분 본인 인증 및 기능 잠금', () {
    late AppState s;

    setUp(() async {
      s = AppState();
      s.phoneVerified = true;
      s.steamId = '76561198034201089';
      await s.verifyPubgNickname('ProPlayer_KR');
    });

    test('닉네임 연결 후 온보딩은 통과하지만 ownershipVerified는 false이다', () {
      expect(s.onboarded, isTrue);
      expect(s.ownershipVerified, isFalse);
    });

    test('미인증 상태에서는 게임 시작(적립) 및 파티 참여/생성이 제한된다', () {
      s.startGame();
      expect(s.isPlaying, isFalse);

      final party = s.parties.first;
      s.requestJoin(party);
      expect(party.requested, isFalse);

      final initialPartyCount = s.parties.length;
      s.createParty(mode: '스쿼드', tags: ['#치킨'], memo: '테스트');
      expect(s.parties.length, initialPartyCount);
    });

    test('인증 시작 시 30분 타이머가 가동되고, 매치 완료 시 정식 인증으로 승격된다', () {
      expect(s.isCasualVerifying, isFalse);
      s.startCasualVerification();
      expect(s.isCasualVerifying, isTrue);
      expect(s.casualVerificationTimeLeft.inMinutes, inInclusiveRange(29, 30));

      // 데모: 캐주얼 5분 생존 매치 감지 완료
      s.debugSimulateCasualMatchPass();
      expect(s.ownershipVerified, isTrue);
      expect(s.isCasualVerifying, isFalse);

      // 인증 후에는 정상적으로 게임 시작 가능
      s.startGame();
      expect(s.isPlaying, isTrue);
    });

    test('스팀과 카카오 파티 모집은 플랫폼별로 완전히 분리된다', () {
      s.debugSkipOnboarding(verified: true);
      expect(s.pubgPlatform, PubgPlatform.steam);

      // 스팀 유저는 카카오 파티에 참가 요청 불가
      final kakaoParty =
          s.parties.firstWhere((p) => p.platform == PubgPlatform.kakao);
      s.requestJoin(kakaoParty);
      expect(kakaoParty.requested, isFalse);

      // 스팀 유저가 만든 파티는 steam 플랫폼으로 생성됨
      s.createParty(mode: '듀오', tags: ['#즐겜'], memo: '스팀 전용');
      expect(s.joinedParty?.platform, PubgPlatform.steam);
      s.leaveParty();

      // 카카오 유저로 전환 시 스팀 파티에 참가 요청 불가 & 카카오 파티 생성
      s.pubgPlatform = PubgPlatform.kakao;
      final steamParty =
          s.parties.firstWhere((p) => p.platform == PubgPlatform.steam);
      s.requestJoin(steamParty);
      expect(steamParty.requested, isFalse);

      s.createParty(mode: '스쿼드', tags: ['#빡겜'], memo: '카카오 전용');
      expect(s.joinedParty?.platform, PubgPlatform.kakao);
    });

    test('데모 토글 도구로 인증/미인증 상태를 즉시 상호 전환할 수 있다', () {
      expect(s.ownershipVerified, isFalse);
      s.debugToggleOwnership();
      expect(s.ownershipVerified, isTrue);
      s.debugToggleOwnership();
      expect(s.ownershipVerified, isFalse);
    });

    test('세션 복원(initSession): 앱 재실행 시 스팀 연동 정보, 닉네임, 상자, 포인트, 미션 진행도, 인증 상태가 복원된다', () async {
      final s1 = AppState();
      s1.verifyPhone(name: '홍길동', phoneNumber: '01012345678');
      await s1.linkSteam();
      await s1.verifyPubgNickname('ProPlayer');
      s1.debugAddBoxes(4);
      s1.completeCasualVerification(); // +30P
      s1.debugAddPoints(55); // 총 85P
      s1.debugCompleteAllMissions();
      s1.claimMission(s1.dailyMissions.first);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final expectedBoxes = s1.normalBoxes;
      final expectedPoints = s1.points;

      // 앱을 종료하고 새로 켠 상황 시뮬레이션
      final s2 = AppState();
      expect(s2.onboarded, isFalse); // 복원 전에는 false
      await s2.initSession();

      expect(s2.onboarded, isTrue); // 복원 후 즉시 온보딩 통과
      expect(s2.pubgNickname, 'ProPlayer');
      expect(s2.ownershipVerified, isTrue);
      expect(s2.normalBoxes, expectedBoxes);
      expect(s2.points, expectedPoints);
      expect(s2.dailyMissions.first.claimed, isTrue);
      expect(s2.dailyMissions[1].isCompleted, isTrue);
    });

    test('출석 룰렛은 무료 1회 + 광고 추가 2회가 제공되며 매일 06:00 KST에 초기화된다', () {
      // KST 2026-04-06 05:50 = UTC 2026-04-05 20:50
      var clock = DateTime.utc(2026, 4, 5, 20, 50);
      final s = AppState(clock: () => clock);

      expect(s.canSpinFreeDailyRoulette, isTrue);
      expect(s.dailyAdRouletteRemaining, 2);

      // 무료 1회 회전
      final freeRes = s.spinDailyAttendanceRoulette();
      s.applyDailyAttendanceResult(freeRes);
      expect(s.canSpinFreeDailyRoulette, isFalse);
      expect(s.canSpinAdDailyRoulette, isTrue);

      // 광고 추가 2회 회전
      final ad1 = s.spinAdDailyRoulette();
      s.applyAdDailyRouletteResult(ad1);
      expect(s.dailyAdRouletteRemaining, 1);

      final ad2 = s.spinAdDailyRoulette();
      s.applyAdDailyRouletteResult(ad2);
      expect(s.dailyAdRouletteRemaining, 0);
      expect(s.canSpinAdDailyRoulette, isFalse);

      // KST 06:00 이후(UTC 21:05)로 시간 경과 시 무료 1회 + 광고 추가 2회 모두 초기화
      clock = DateTime.utc(2026, 4, 5, 21, 5);
      final nextRes = s.spinDailyAttendanceRoulette();
      expect(nextRes.streak, 2);
      expect(s.dailyAdRouletteRemaining, 2);
    });

    test('매치할 때마다 오늘 총 플레이시간이 누적되고, 5분마다 즉시 포인트 수령·광고로 +25분 확장·06시 초기화가 동작한다', () async {
      var clock = DateTime.utc(2026, 4, 5, 20, 30); // KST 05:30
      final s = AppState(clock: () => clock);
      s.completeCasualVerification();
      expect(s.todayPlayMinutes, 0);
      expect(s.normalBoxes, 0);

      // 0. 1분 미만(0분)은 미반영되고, 2분 + 3분 짧은 매치도 누적되어 5분(1구간) 해금된다
      s.sessionMinutes = 0;
      final stZero = s.endGame();
      expect(stZero.addedPlayMinutes, 0);
      expect(s.todayPlayMinutes, 0);

      s.sessionMinutes = 2;
      final stShort1 = s.endGame();
      expect(stShort1.addedPlayMinutes, 2);
      expect(stShort1.match.isTimeRecorded, isTrue);
      expect(s.todayPlayMinutes, 2);
      expect(s.unlockedPlayRewardSteps, 0);

      s.sessionMinutes = 3;
      final stShort2 = s.endGame();
      expect(stShort2.addedPlayMinutes, 3);
      expect(s.todayPlayMinutes, 5);
      expect(s.unlockedPlayRewardSteps, 1);

      // 1. 추가 매치(4분 + 6분 = +10분 → 총 15분) 플레이 시 자투리 시간 손실 없이 총 3구간 해금
      s.sessionMinutes = 4;
      final st1 = s.endGame();
      expect(st1.addedPlayMinutes, 4);
      expect(st1.match.isTimeRecorded, isTrue);
      expect(s.todayPlayMinutes, 9);
      expect(s.unlockedPlayRewardSteps, 1);

      s.sessionMinutes = 6;
      final st2 = s.endGame();
      expect(st2.addedPlayMinutes, 6);
      expect(s.todayPlayMinutes, 15);
      expect(s.unlockedPlayRewardSteps, 3);
      expect(s.claimablePlayRewardCount, 3);

      // 2. 게이지 스텝 수령 시 보급상자가 아닌 즉시 포인트가 지급되고 중복 수령이 방지된다
      final beforePoints = s.points;
      final beforeBoxes = s.normalBoxes;
      final res1 = await s.claimPlaytimeStepAsync(1);
      expect(res1, isNotNull);
      expect(res1!.points, greaterThan(0));
      expect(s.points, beforePoints + res1.points);
      expect(s.normalBoxes, beforeBoxes); // 보급상자 지급 아님
      expect(s.isPlayStepClaimed(1), isTrue);
      expect(s.claimablePlayRewardCount, 2);

      // 중복 수령 방지
      final dupRes = await s.claimPlaytimeStepAsync(1);
      expect(dupRes, isNull);

      // 3. 기본 한도(100분) 초과 플레이 후 광고 시청으로 +25분씩 최대 3회(125→150→175분) 확장 검증
      s.debugAddPlayMinutes(100); // 총 115분
      expect(s.todayPlayMinutes, 115);
      expect(s.effectiveDailyPlayMinutesCap, Economy.dailyPlayMinutesCap);
      expect(s.unlockedPlayRewardSteps, 20);
      expect(s.canExpandDailyPlayMinutes, isTrue);

      // 1회차: 100 → 125분
      expect(await s.expandDailyPlayMinutesWithAdAsync(), isTrue);
      expect(s.effectiveDailyPlayMinutesCap, 125);
      expect(s.dailyExtraPlayExpandUsed, 1);
      expect(s.canExpandDailyPlayMinutes, isTrue);
      expect(s.unlockedPlayRewardSteps, 23); // 115분 → 21, 22, 23구간 즉시 해금

      // 2회차: 125 → 150분
      expect(await s.expandDailyPlayMinutesWithAdAsync(), isTrue);
      expect(s.effectiveDailyPlayMinutesCap, 150);
      expect(s.dailyExtraPlayExpandUsed, 2);
      expect(s.canExpandDailyPlayMinutes, isTrue);

      // 3회차: 150 → 175분 (최대)
      expect(await s.expandDailyPlayMinutesWithAdAsync(), isTrue);
      expect(
        s.effectiveDailyPlayMinutesCap,
        Economy.dailyPlayMinutesCap + Economy.dailyExtraPlayMinutesMaxTotal,
      );
      expect(s.dailyExtraPlayExpandUsed, 3);
      expect(s.canExpandDailyPlayMinutes, isFalse);

      // 4회차: 한도 초과로 불가
      expect(await s.expandDailyPlayMinutesWithAdAsync(), isFalse);

      // 4. 오전 06:00 KST 경과 시 플레이시간, 수령 스텝, 광고 확장 한도가 모두 초기화된다
      clock = DateTime.utc(2026, 4, 5, 21, 10); // KST 06:10
      expect(s.refreshResets(), isTrue);
      expect(s.todayPlayMinutes, 0);
      expect(s.claimedPlaySteps, isEmpty);
      expect(s.effectiveDailyPlayMinutesCap, Economy.dailyPlayMinutesCap);
      expect(s.canExpandDailyPlayMinutes, isTrue);
    });

    test('데모 전체 진행도 초기화(debugResetAllProgress) 호출 시 포인트·상자는 유지하고 미션·시간구간·룰렛·퀴즈가 모두 초기화된다', () async {
      final clock = kst(2026, 12, 4, 14, 0);
      final s = AppState(clock: () => clock);
      s.debugSkipOnboarding(verified: true);

      // 1) 일일·주간 미션 완료 후 일부 수령
      s.debugCompleteAllMissions();
      s.debugCompleteWeeklyMissions();
      final claimedBoxes = s.claimAllMissions();
      expect(claimedBoxes, greaterThan(0));
      expect(s.dailyMissions.every((m) => m.claimed), isTrue);
      expect(s.weeklyMissions.every((m) => m.claimed), isTrue);

      // 2) 플레이시간 누적, 구간 수령, 광고 확장 사용
      s.debugAddPlayMinutes(30);
      expect(await s.claimPlaytimeStepAsync(1), isNotNull);
      expect(await s.claimPlaytimeStepAsync(2), isNotNull);
      expect(await s.expandDailyPlayMinutesWithAdAsync(), isTrue);
      expect(s.claimedPlaySteps, containsAll(<int>[1, 2]));
      expect(s.dailyExtraPlayExpandUsed, 1);

      // 3) 출석 무료 룰렛 + 광고 추가 룰렛 2회 모두 소진
      final freeSpin = s.spinDailyAttendanceRoulette();
      s.applyDailyAttendanceResult(freeSpin);
      final adSpin1 = s.spinAdDailyRoulette();
      s.applyAdDailyRouletteResult(adSpin1);
      final adSpin2 = s.spinAdDailyRoulette();
      s.applyAdDailyRouletteResult(adSpin2);
      expect(s.attendedToday, isTrue);
      expect(s.canSpinFreeDailyRoulette, isFalse);
      expect(s.canSpinAdDailyRoulette, isFalse);

      // 4) 배그 OX 퀴즈 기본 1회 + 광고 추가 1회 모두 소진
      final q1 = s.getActiveQuiz();
      expect(await s.submitDailyQuizAsync(q1.answer), isNotNull);
      expect(await s.unlockExtraQuizWithAdAsync(), isTrue);
      final q2 = s.getActiveQuiz();
      expect(await s.submitDailyQuizAsync(q2.answer), isNotNull);
      expect(s.isDailyQuizAllDone, isTrue);

      // 보유 포인트/상자/열쇠 기준점 기록
      s.debugAddPoints(1000);
      s.debugAddGoldenBoxes(1);
      final savedPoints = s.points;
      final savedBoxes = s.normalBoxes;
      final savedGolden = s.goldenBoxes;

      // 실행: 데모 전체 진행도 한번에 초기화
      await s.debugResetAllProgress();

      // 검증 A: 보유 포인트·보급상자·비밀의 방 열쇠·온보딩 상태는 그대로 보존
      expect(s.points, savedPoints);
      expect(s.normalBoxes, savedBoxes);
      expect(s.goldenBoxes, savedGolden);
      expect(s.onboarded, isTrue);
      expect(s.ownershipVerified, isTrue);

      // 검증 B: 일일·주간 미션 진행도 및 수령 여부 모두 초기화
      expect(s.dailyMissions.every((m) => m.progress == 0 && !m.claimed), isTrue);
      expect(s.weeklyMissions.every((m) => m.progress == 0 && !m.claimed), isTrue);
      expect(s.todayMissionBoxesEarned, 0);
      expect(s.weekMissionBoxesEarned, 0);

      // 검증 C: 플레이시간 구간 및 광고 확장 한도 모두 초기화 (재수령 가능)
      expect(s.todayPlayMinutes, 0);
      expect(s.claimedPlaySteps, isEmpty);
      expect(s.dailyExtraPlayExpandUsed, 0);
      expect(s.canExpandDailyPlayMinutes, isTrue);
      s.debugAddPlayMinutes(5);
      expect(await s.claimPlaytimeStepAsync(1), isNotNull);

      // 검증 D: 출석·광고 룰렛 모두 초기화 (무료 회전 즉시 가능)
      expect(s.attendedToday, isFalse);
      expect(s.canSpinFreeDailyRoulette, isTrue);
      expect(s.dailyAdRouletteRemaining, Economy.dailyAdRouletteCap);

      // 검증 E: 배그 OX 퀴즈 모두 초기화 (기본 풀이 + 광고 해금 즉시 가능)
      expect(s.effectiveDailyQuizPlayed, 0);
      expect(s.effectiveDailyQuizAdUnlocked, 0);
      expect(s.canAnswerDailyQuiz, isTrue);
      expect(s.lastQuizResult, isNull);
    });
  });
}
