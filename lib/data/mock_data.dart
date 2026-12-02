import 'dart:math';

import 'package:flutter/material.dart';

import '../models/models.dart';

/// 백엔드/PUBG API 연동 전까지 사용하는 목업 데이터.
class MockData {
  MockData._();

  static const maps = ['에란겔', '미라마', '태이고', '비켄디', '론도', '데스턴'];
  static const tiers = ['브론즈', '실버', '골드', '플래티넘', '다이아몬드', '마스터'];
  static const partyTags = ['#존버', '#대꼴', '#즐겜', '#초보', '#빡겜', '#마이크', '#성인'];

  static PlayerStats playerFor(String nickname, Random r) => PlayerStats(
        nickname: nickname,
        tier: '${tiers[r.nextInt(tiers.length)]} ${r.nextInt(5) + 1}',
        kda: 0.6 + r.nextDouble() * 3,
        avgDamage: 120 + r.nextInt(330),
        avgRank: 4 + r.nextDouble() * 14,
      );

  static PlayerStats randomRequester(Random r) {
    const names = ['밤까마귀', 'K98_Lover', '자기장러너', 'FlareGun', '보급상자도둑', 'Pan_Master'];
    return playerFor(names[r.nextInt(names.length)], r);
  }

  static MatchRecord randomMatch(
    Random r, {
    required int minutes,
    required String mode,
    required int timeBoxesAwarded,
    int playMinutesGranted = 0,
    required int minMinutes,
    bool partyVerified = false,
  }) {
    const totalTeams = 25;
    final rank = min(totalTeams, 1 + (pow(r.nextDouble(), 1.6) * totalTeams).floor());
    final kills = r.nextInt(rank <= 5 ? 9 : 5);
    final assists = r.nextInt(4);
    final dbnos = max(kills, kills + r.nextInt(2));
    final headshots = kills > 0 ? r.nextInt(kills + 1) : 0;
    final damage = kills * 85 + assists * 35 + r.nextInt(160);
    final tooShort = minutes < minMinutes;
    final awarded = tooShort ? 0 : timeBoxesAwarded;
    const sampleMates = ['K98_Lover', '밤까마귀', '자기장러너', 'Pan_Master', 'FlareGun'];
    final mateCount = mode.contains('스쿼드')
        ? 3
        : mode.contains('듀오')
            ? 1
            : 0;
    final mates = List.generate(mateCount, (i) {
      final mk = r.nextInt(5);
      final ma = r.nextInt(4);
      return MatchTeammate(
        name: sampleMates[(i + r.nextInt(sampleMates.length)) % sampleMates.length],
        kills: mk,
        assists: ma,
        dbnos: mk + r.nextInt(2),
        headshotKills: mk > 0 ? r.nextInt(mk + 1) : 0,
        damage: mk * 80 + ma * 30 + r.nextInt(140),
        survived: Duration(minutes: max(1, min(minutes, 35) - r.nextInt(4))),
      );
    });
    final cappedMin = min(minutes, 35);
    final recordedMin = tooShort ? 0 : (playMinutesGranted > 0 ? playMinutesGranted : cappedMin);
    return MatchRecord(
      id: 'match-${DateTime.now().millisecondsSinceEpoch}',
      map: maps[r.nextInt(maps.length)],
      mode: mode,
      rank: rank,
      totalTeams: totalTeams,
      kills: kills,
      damage: damage,
      survived: Duration(minutes: cappedMin),
      playedAt: DateTime.now(),
      boxesAwarded: awarded,
      playMinutesGranted: recordedMin,
      partyVerified: partyVerified,
      rejectReason: tooShort ? '최소 생존 시간($minMinutes분) 미달' : null,
      assists: assists,
      dbnos: dbnos,
      headshotKills: headshots,
      longestKill: kills > 0 ? 40 + r.nextInt(280) : 0,
      totalDistanceM: minutes * 180 + r.nextInt(600),
      heals: 1 + r.nextInt(6),
      boosts: 1 + r.nextInt(5),
      teammates: mates,
      hasTeammateMeta: true,
      isPreSignup: false,
      rewardStatus: tooShort ? 'UNDER_5MIN' : 'TIME_RECORDED',
    );
  }

  /// 앱 내 [일일 미션함] 8종 구성 (총 상자 12개)
  static List<Mission> dailyMissions() => [
        Mission(
          id: 'first_match',
          title: '오늘 첫 매치 완주',
          subtitle: '생존 5분 이상 매치 1판 플레이',
          target: 1,
          rewardBoxes: 1,
          icon: Icons.flag,
        ),
        Mission(
          id: 'survive_60m',
          title: '일일 누적 매치 플레이 60분',
          subtitle: '오늘 매치 생존 시간 합계 60분 달성',
          target: 60,
          rewardBoxes: 1,
          icon: Icons.schedule,
        ),
        Mission(
          id: 'survive_120m',
          title: '일일 누적 매치 플레이 120분',
          subtitle: '오늘 매치 생존 시간 합계 120분 달성',
          target: 120,
          rewardBoxes: 2,
          icon: Icons.timer,
        ),
        Mission(
          id: 'kills_5',
          title: '일일 누적 5킬 달성',
          subtitle: '오늘 매치 킬 수 합산 5킬 이상',
          target: 5,
          rewardBoxes: 1,
          icon: Icons.gps_fixed,
        ),
        Mission(
          id: 'kills_12',
          title: '일일 누적 12킬 학살자',
          subtitle: '오늘 매치 킬 수 합산 12킬 이상',
          target: 12,
          rewardBoxes: 2,
          icon: Icons.local_fire_department,
        ),
        Mission(
          id: 'damage_1500',
          title: '일일 누적 딜량 1,500 달성',
          subtitle: '오늘 매치 데미지 합산 1,500 이상',
          target: 1500,
          rewardBoxes: 1,
          icon: Icons.bolt,
        ),
        Mission(
          id: 'top10_3',
          title: 'TOP 10 진입 3회',
          subtitle: '오늘 매치에서 10위 이내 3회 달성',
          target: 3,
          rewardBoxes: 2,
          icon: Icons.military_tech,
        ),
        Mission(
          id: 'win_1',
          title: '오늘 저녁은 치킨이닭! (1위)',
          subtitle: '오늘 매치에서 치킨(1위) 1회 달성',
          target: 1,
          rewardBoxes: 2,
          icon: Icons.emoji_events,
        ),
      ];

  /// 주간 미션 7종 (총 20상자, 매주 수요일 06:00 초기화)
  static List<Mission> weeklyMissions() => [
        Mission(
          id: 'w_play_days_5',
          title: '주간 5일 플레이',
          subtitle: '이번 주 서로 다른 5일 동안 매치 완주',
          target: 5,
          rewardBoxes: 3,
          icon: Icons.calendar_month,
          period: MissionPeriod.weekly,
        ),
        Mission(
          id: 'w_daily_clear_3',
          title: '일일 미션 올클리어 3회',
          subtitle: '이번 주 일일 미션 8종을 모두 달성한 날 3일',
          target: 3,
          rewardBoxes: 4,
          icon: Icons.task_alt,
          period: MissionPeriod.weekly,
        ),
        Mission(
          id: 'w_survive_600m',
          title: '주간 누적 플레이 600분',
          subtitle: '이번 주 매치 생존 시간 합계 600분 달성',
          target: 600,
          rewardBoxes: 3,
          icon: Icons.hourglass_bottom,
          period: MissionPeriod.weekly,
        ),
        Mission(
          id: 'w_kills_50',
          title: '주간 누적 50킬',
          subtitle: '이번 주 매치 킬 수 합산 50킬 이상',
          target: 50,
          rewardBoxes: 3,
          icon: Icons.gps_fixed,
          period: MissionPeriod.weekly,
        ),
        Mission(
          id: 'w_damage_10000',
          title: '주간 누적 딜량 10,000',
          subtitle: '이번 주 매치 데미지 합산 10,000 이상',
          target: 10000,
          rewardBoxes: 2,
          icon: Icons.bolt,
          period: MissionPeriod.weekly,
        ),
        Mission(
          id: 'w_top10_15',
          title: '주간 TOP 10 진입 15회',
          subtitle: '이번 주 매치에서 10위 이내 15회 달성',
          target: 15,
          rewardBoxes: 2,
          icon: Icons.military_tech,
          period: MissionPeriod.weekly,
        ),
        Mission(
          id: 'w_win_3',
          title: '주간 치킨 3회',
          subtitle: '이번 주 매치에서 치킨(1위) 3회 달성',
          target: 3,
          rewardBoxes: 3,
          icon: Icons.emoji_events,
          period: MissionPeriod.weekly,
        ),
      ];

  static String giftPin(Random r) =>
      List.generate(4, (_) => (1000 + r.nextInt(9000)).toString()).join('-');

  static const giftCards = [
    GiftCard(id: 'cul-5k', brand: '문화상품권', faceValue: 5000, color: Color(0xFFF07A6E), icon: Icons.local_activity),
    GiftCard(id: 'cul-10k', brand: '문화상품권', faceValue: 10000, discountRate: 0.01, color: Color(0xFFF07A6E), icon: Icons.local_activity),
    GiftCard(id: 'cul-50k', brand: '문화상품권', faceValue: 50000, discountRate: 0.02, color: Color(0xFFF07A6E), icon: Icons.local_activity),
    GiftCard(id: 'gp-5k', brand: '구글플레이 기프트코드', faceValue: 5000, color: Color(0xFF3CC9A5), icon: Icons.shop),
    GiftCard(id: 'gp-10k', brand: '구글플레이 기프트코드', faceValue: 10000, discountRate: 0.01, color: Color(0xFF3CC9A5), icon: Icons.shop),
    GiftCard(id: 'cvs-3k', brand: '편의점 모바일상품권', faceValue: 3000, color: Color(0xFF7A9BFF), icon: Icons.storefront),
  ];

  static List<PartyPost> parties() {
    final now = DateTime.now();
    return [
      PartyPost(
        id: 'p1',
        leader: const PlayerStats(
          nickname: 'Chicken_Hunter',
          tier: '다이아몬드 3',
          kda: 3.42,
          avgDamage: 412,
          avgRank: 6.8,
          mainRole: '오더 · 돌격',
          top10Rate: 58.2,
        ),
        mode: '스쿼드',
        maxMembers: 4,
        currentMembers: 2,
        members: const [
          PlayerStats(
            nickname: 'Chicken_Hunter',
            tier: '다이아몬드 3',
            kda: 3.42,
            avgDamage: 412,
            avgRank: 6.8,
            mainRole: '오더 · 돌격',
            top10Rate: 58.2,
          ),
          PlayerStats(
            nickname: '스나이퍼K',
            tier: '플래티넘 2',
            kda: 2.85,
            avgDamage: 360,
            avgRank: 8.4,
            mainRole: 'DMR/SR 저격',
            top10Rate: 49.0,
          ),
        ],
        tags: ['#빡겜', '#마이크'],
        memo: '에란겔 위주, 디코 필수입니다',
        createdAt: now.subtract(const Duration(minutes: 3)),
      ),
      PartyPost(
        id: 'p2',
        platform: PubgPlatform.kakao,
        leader: const PlayerStats(
          nickname: '존버장인',
          tier: '골드 2',
          kda: 1.21,
          avgDamage: 188,
          avgRank: 9.4,
          mainRole: '생존 · 운영',
          top10Rate: 44.1,
        ),
        mode: '듀오',
        maxMembers: 2,
        currentMembers: 1,
        tags: ['#존버', '#즐겜'],
        memo: '천천히 순위 올려요~',
        createdAt: now.subtract(const Duration(minutes: 8)),
      ),
      PartyPost(
        id: 'p3',
        leader: const PlayerStats(
          nickname: 'FirstBlood_K',
          tier: '플래티넘 1',
          kda: 2.65,
          avgDamage: 334,
          avgRank: 11.2,
          mainRole: '엔트리 돌격',
          top10Rate: 36.5,
        ),
        mode: '스쿼드',
        maxMembers: 4,
        currentMembers: 3,
        members: const [
          PlayerStats(
            nickname: 'FirstBlood_K',
            tier: '플래티넘 1',
            kda: 2.65,
            avgDamage: 334,
            avgRank: 11.2,
            mainRole: '엔트리 돌격',
            top10Rate: 36.5,
          ),
          PlayerStats(
            nickname: '연막술사',
            tier: '골드 1',
            kda: 1.95,
            avgDamage: 245,
            avgRank: 12.0,
            mainRole: '서포트 · 유틸',
            top10Rate: 33.2,
          ),
          PlayerStats(
            nickname: '포친키보안관',
            tier: '플래티넘 4',
            kda: 2.30,
            avgDamage: 290,
            avgRank: 10.8,
            mainRole: '근접전 돌격',
            top10Rate: 38.0,
          ),
        ],
        tags: ['#대꼴', '#빡겜'],
        memo: '핫드랍 좋아하는 분만',
        createdAt: now.subtract(const Duration(minutes: 15)),
      ),
      PartyPost(
        id: 'p4',
        platform: PubgPlatform.kakao,
        leader: const PlayerStats(
          nickname: 'Miramar_Bus',
          tier: '마스터 1',
          kda: 4.15,
          avgDamage: 485,
          avgRank: 4.9,
          mainRole: '오더 · 운영',
          top10Rate: 68.5,
        ),
        mode: '스쿼드',
        maxMembers: 4,
        currentMembers: 2,
        members: const [
          PlayerStats(
            nickname: 'Miramar_Bus',
            tier: '마스터 1',
            kda: 4.15,
            avgDamage: 485,
            avgRank: 4.9,
            mainRole: '오더 · 운영',
            top10Rate: 68.5,
          ),
          PlayerStats(
            nickname: 'Beryl_God',
            tier: '다이아몬드 1',
            kda: 3.70,
            avgDamage: 440,
            avgRank: 5.5,
            mainRole: '돌격',
            top10Rate: 61.0,
          ),
        ],
        tags: ['#빡겜', '#마이크', '#성인'],
        memo: '미라마·에란겔 점수작, 딜량 350+ 환영',
        createdAt: now.subtract(const Duration(minutes: 18)),
      ),
      PartyPost(
        id: 'p5',
        leader: const PlayerStats(
          nickname: '태이고고라니',
          tier: '골드 4',
          kda: 1.52,
          avgDamage: 215,
          avgRank: 10.1,
          mainRole: '서포트',
          top10Rate: 39.0,
        ),
        mode: '스쿼드',
        maxMembers: 4,
        currentMembers: 2,
        members: const [
          PlayerStats(
            nickname: '태이고고라니',
            tier: '골드 4',
            kda: 1.52,
            avgDamage: 215,
            avgRank: 10.1,
            mainRole: '서포트',
            top10Rate: 39.0,
          ),
          PlayerStats(
            nickname: '구급상자셔틀',
            tier: '실버 1',
            kda: 1.18,
            avgDamage: 175,
            avgRank: 11.4,
            mainRole: '운영',
            top10Rate: 35.5,
          ),
        ],
        tags: ['#즐겜', '#마이크'],
        memo: '화 안 내고 재미있게 치킨 노려볼 분!',
        createdAt: now.subtract(const Duration(minutes: 25)),
      ),
      PartyPost(
        id: 'p6',
        platform: PubgPlatform.kakao,
        leader: const PlayerStats(
          nickname: 'Kar98_OneShot',
          tier: '다이아몬드 4',
          kda: 2.95,
          avgDamage: 378,
          avgRank: 7.6,
          mainRole: '저격',
          top10Rate: 52.4,
        ),
        mode: '듀오',
        maxMembers: 2,
        currentMembers: 1,
        tags: ['#빡겜', '#마이크'],
        memo: '앞라인 잡아주실 돌격수 듀오 구해요',
        createdAt: now.subtract(const Duration(minutes: 29)),
      ),
      PartyPost(
        id: 'p7',
        leader: const PlayerStats(
          nickname: '부트캠프청소부',
          tier: '플래티넘 2',
          kda: 3.10,
          avgDamage: 395,
          avgRank: 12.8,
          mainRole: '돌격',
          top10Rate: 31.0,
        ),
        mode: '듀오',
        maxMembers: 2,
        currentMembers: 1,
        tags: ['#대꼴', '#마이크'],
        memo: '비행기 내리자마자 교전! 샷건·SMG 러버',
        createdAt: now.subtract(const Duration(minutes: 34)),
      ),
      PartyPost(
        id: 'p8',
        platform: PubgPlatform.kakao,
        leader: const PlayerStats(
          nickname: '퇴근후한판',
          tier: '골드 1',
          kda: 1.75,
          avgDamage: 248,
          avgRank: 8.9,
          mainRole: '올라운더',
          top10Rate: 46.0,
        ),
        mode: '스쿼드',
        maxMembers: 4,
        currentMembers: 3,
        members: const [
          PlayerStats(
            nickname: '퇴근후한판',
            tier: '골드 1',
            kda: 1.75,
            avgDamage: 248,
            avgRank: 8.9,
            mainRole: '올라운더',
            top10Rate: 46.0,
          ),
          PlayerStats(
            nickname: '맥주한캔배그',
            tier: '골드 3',
            kda: 1.40,
            avgDamage: 205,
            avgRank: 9.8,
            mainRole: '서포트',
            top10Rate: 41.2,
          ),
          PlayerStats(
            nickname: '야근탈출러',
            tier: '플래티넘 4',
            kda: 2.05,
            avgDamage: 270,
            avgRank: 8.5,
            mainRole: '저격',
            top10Rate: 48.0,
          ),
        ],
        tags: ['#성인', '#즐겜', '#마이크'],
        memo: '직장인 스쿼드 마지막 1자리! 매너겜 해요',
        createdAt: now.subtract(const Duration(minutes: 41)),
      ),
      PartyPost(
        id: 'p9',
        leader: const PlayerStats(
          nickname: '자기장박사',
          tier: '플래티넘 3',
          kda: 1.88,
          avgDamage: 262,
          avgRank: 6.2,
          mainRole: '오더 · 운영',
          top10Rate: 62.0,
        ),
        mode: '스쿼드',
        maxMembers: 4,
        currentMembers: 1,
        tags: ['#존버', '#빡겜', '#마이크'],
        memo: '외곽 파밍 후 중앙 집단지 운영으로 순방 노립니다',
        createdAt: now.subtract(const Duration(minutes: 48)),
      ),
      PartyPost(
        id: 'p10',
        platform: PubgPlatform.kakao,
        leader: const PlayerStats(
          nickname: '배린이구출대',
          tier: '다이아몬드 2',
          kda: 3.25,
          avgDamage: 390,
          avgRank: 7.1,
          mainRole: '올라운더',
          top10Rate: 55.8,
        ),
        mode: '듀오',
        maxMembers: 2,
        currentMembers: 1,
        tags: ['#초보', '#즐겜', '#마이크'],
        memo: '초보·복귀 유저 환영! 파밍부터 브리핑까지 알려드려요',
        createdAt: now.subtract(const Duration(minutes: 55)),
      ),
      PartyPost(
        id: 'p11',
        leader: const PlayerStats(
          nickname: '론도급행열차',
          tier: '실버 2',
          kda: 1.05,
          avgDamage: 162,
          avgRank: 11.9,
          mainRole: '서포트',
          top10Rate: 34.0,
        ),
        mode: '스쿼드',
        maxMembers: 4,
        currentMembers: 2,
        members: const [
          PlayerStats(
            nickname: '론도급행열차',
            tier: '실버 2',
            kda: 1.05,
            avgDamage: 162,
            avgRank: 11.9,
            mainRole: '서포트',
            top10Rate: 34.0,
          ),
          PlayerStats(
            nickname: '비켄디눈사람',
            tier: '골드 5',
            kda: 1.28,
            avgDamage: 190,
            avgRank: 10.5,
            mainRole: '올라운더',
            top10Rate: 37.5,
          ),
        ],
        tags: ['#즐겜', '#존버'],
        memo: '마이크 없이 핑으로만 편하게 하실 분도 OK',
        createdAt: now.subtract(const Duration(hours: 1, minutes: 5)),
      ),
      PartyPost(
        id: 'p12',
        platform: PubgPlatform.kakao,
        leader: const PlayerStats(
          nickname: 'M416_FullParts',
          tier: '플래티넘 1',
          kda: 2.54,
          avgDamage: 325,
          avgRank: 8.1,
          mainRole: '돌격',
          top10Rate: 50.2,
        ),
        mode: '듀오',
        maxMembers: 2,
        currentMembers: 1,
        tags: ['#빡겜', '#성인'],
        memo: '20대 이상 매너 브리핑 듀오 구합니다 (부스터작 환영)',
        createdAt: now.subtract(const Duration(hours: 1, minutes: 18)),
      ),
      PartyPost(
        id: 'p13',
        leader: const PlayerStats(
          nickname: '뉴비환영',
          tier: '실버 4',
          kda: 0.84,
          avgDamage: 131,
          avgRank: 13.7,
          mainRole: '올라운더',
          top10Rate: 22.0,
        ),
        mode: '듀오',
        maxMembers: 2,
        currentMembers: 1,
        tags: ['#초보', '#즐겜'],
        memo: '복귀 유저입니다. 편하게 해요',
        createdAt: now.subtract(const Duration(hours: 1, minutes: 32)),
      ),
    ];
  }
}
