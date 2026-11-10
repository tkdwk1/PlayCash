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
    required int minMinutes,
    bool partyVerified = false,
  }) {
    const totalTeams = 25;
    final rank = min(totalTeams, 1 + (pow(r.nextDouble(), 1.6) * totalTeams).floor());
    final kills = r.nextInt(rank <= 5 ? 9 : 5);
    final damage = kills * 85 + r.nextInt(160);
    final tooShort = minutes < minMinutes;
    return MatchRecord(
      id: 'match-${DateTime.now().millisecondsSinceEpoch}',
      map: maps[r.nextInt(maps.length)],
      mode: mode,
      rank: rank,
      totalTeams: totalTeams,
      kills: kills,
      damage: damage,
      survived: Duration(minutes: min(minutes, 35)),
      playedAt: DateTime.now(),
      boxesAwarded: tooShort ? 0 : timeBoxesAwarded,
      partyVerified: partyVerified,
      rejectReason: tooShort ? '최소 생존 시간($minMinutes분) 미달' : null,
    );
  }

  /// 앱 내 [일일 미션함] 8종 구성 (총 상자 12개)
  static List<DailyMission> dailyMissions() => [
        DailyMission(
          id: 'first_match',
          title: '오늘 첫 매치 완주',
          subtitle: '생존 5분 이상 매치 1판 플레이',
          target: 1,
          rewardBoxes: 1,
          icon: Icons.flag,
        ),
        DailyMission(
          id: 'survive_60m',
          title: '일일 누적 매치 플레이 60분',
          subtitle: '오늘 매치 생존 시간 합계 60분 달성',
          target: 60,
          rewardBoxes: 1,
          icon: Icons.schedule,
        ),
        DailyMission(
          id: 'survive_120m',
          title: '일일 누적 매치 플레이 120분',
          subtitle: '오늘 매치 생존 시간 합계 120분 달성',
          target: 120,
          rewardBoxes: 2,
          icon: Icons.timer,
        ),
        DailyMission(
          id: 'kills_5',
          title: '일일 누적 5킬 달성',
          subtitle: '오늘 매치 킬 수 합산 5킬 이상',
          target: 5,
          rewardBoxes: 1,
          icon: Icons.gps_fixed,
        ),
        DailyMission(
          id: 'kills_12',
          title: '일일 누적 12킬 학살자',
          subtitle: '오늘 매치 킬 수 합산 12킬 이상',
          target: 12,
          rewardBoxes: 2,
          icon: Icons.local_fire_department,
        ),
        DailyMission(
          id: 'damage_1500',
          title: '일일 누적 딜량 1,500 달성',
          subtitle: '오늘 매치 데미지 합산 1,500 이상',
          target: 1500,
          rewardBoxes: 1,
          icon: Icons.bolt,
        ),
        DailyMission(
          id: 'top10_3',
          title: 'TOP 10 진입 3회',
          subtitle: '오늘 매치에서 10위 이내 3회 달성',
          target: 3,
          rewardBoxes: 2,
          icon: Icons.military_tech,
        ),
        DailyMission(
          id: 'win_1',
          title: '오늘 저녁은 치킨이닭! (1위)',
          subtitle: '오늘 매치에서 치킨(1위) 1회 달성',
          target: 1,
          rewardBoxes: 2,
          icon: Icons.emoji_events,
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
        createdAt: now.subtract(const Duration(minutes: 22)),
      ),
    ];
  }
}
