import 'package:flutter/material.dart';

import '../utils/format.dart';

enum PubgPlatform {
  steam('steam', 'Steam'),
  kakao('kakao', '카카오 배틀그라운드');

  const PubgPlatform(this.shard, this.label);
  final String shard;
  final String label;

  static PubgPlatform fromShard(String? value) =>
      value == 'kakao' ? PubgPlatform.kakao : PubgPlatform.steam;
}

enum RewardSource { box, golden, ad, attendance, roulette, exchange, party, system }

class RewardLog {
  const RewardLog({
    required this.at,
    required this.title,
    required this.points,
    required this.source,
  });

  final DateTime at;
  final String title;
  final int points;
  final RewardSource source;

  Map<String, dynamic> toJson() => {
        'at': at.toIso8601String(),
        'title': title,
        'points': points,
        'source': source.name,
      };

  factory RewardLog.fromJson(Map<String, dynamic> json) => RewardLog(
        at: DateTime.tryParse(json['at'] as String? ?? '') ?? DateTime.now(),
        title: json['title'] as String? ?? '포인트 적립',
        points: json['points'] as int? ?? 0,
        source: RewardSource.values.firstWhere(
          (s) => s.name == json['source'],
          orElse: () => RewardSource.system,
        ),
      );
}

/// 공식 API로 감지된 매치 결과 (프로토타입에서는 목업)
class MatchRecord {
  const MatchRecord({
    required this.id,
    required this.map,
    required this.mode,
    required this.rank,
    required this.totalTeams,
    required this.kills,
    required this.damage,
    required this.survived,
    required this.playedAt,
    required this.boxesAwarded,
    this.partyVerified = false,
    this.rejectReason,
  });

  final String id;
  final String map;
  final String mode;
  final int rank;
  final int totalTeams;
  final int kills;
  final int damage;
  final Duration survived;
  final DateTime playedAt;
  final int boxesAwarded;
  final bool partyVerified;
  final String? rejectReason;
}

class PlayerStats {
  const PlayerStats({
    required this.nickname,
    required this.tier,
    required this.kda,
    required this.avgDamage,
    required this.avgRank,
    this.mainRole = '올라운더',
    this.top10Rate = 42.5,
  });

  final String nickname;
  final String tier;
  final double kda;
  final int avgDamage;

  /// 최근 20판 평균 등수
  final double avgRank;

  /// 주 포지션 (돌격, 저격, 오더, 올라운더)
  final String mainRole;

  /// 탑10 비율 (%)
  final double top10Rate;
}

class GiftCard {
  const GiftCard({
    required this.id,
    required this.brand,
    required this.faceValue,
    required this.color,
    required this.icon,
    this.discountRate = 0,
  });

  final String id;
  final String brand;
  final int faceValue;
  final double discountRate;
  final Color color;
  final IconData icon;

  String get title => '$brand ${fmtWon(faceValue)}';

  /// 1P = 1원 기준. 고액권은 포인트 할인 (6.2 락인 전략)
  int get pricePoints => (faceValue * (1 - discountRate)).round();
}

enum OrderStatus { reviewing, issued }

class ExchangeOrder {
  ExchangeOrder({required this.id, required this.card, required this.at});

  final String id;
  final GiftCard card;
  final DateTime at;
  OrderStatus status = OrderStatus.reviewing;
  String? pin;
}

class PartyPost {
  PartyPost({
    required this.id,
    required this.leader,
    required this.mode,
    required this.maxMembers,
    required this.currentMembers,
    required this.tags,
    required this.memo,
    required this.createdAt,
    this.platform = PubgPlatform.steam,
    this.isMine = false,
    List<PlayerStats>? members,
  }) : members = members != null
            ? List<PlayerStats>.from(members)
            : <PlayerStats>[leader];

  final String id;
  final PlayerStats leader;
  final String mode; // 듀오 / 스쿼드
  final int maxMembers;
  int currentMembers;
  final List<String> tags;
  final String memo;
  final DateTime createdAt;
  final PubgPlatform platform;
  final bool isMine;
  bool requested = false;
  final List<PlayerStats> members;

  bool get isFull => currentMembers >= maxMembers;
}

/// 파티 매칭용 내 선호 설정 (파티 탭에서 미리 저장)
/// 실서비스에서는 Firestore `users/{uid}.partyPreferences` 에 저장합니다.
class PartyPreferences {
  const PartyPreferences({
    this.mode = anyMode,
    this.tags = const {},
    this.role = '올라운더',
  });

  static const anyMode = '상관없음';
  static const modes = [anyMode, '듀오', '스쿼드'];
  static const roles = ['올라운더', '오더', '돌격', '저격', '서포트', '운영'];
  static const maxTags = 3;

  /// 선호 게임 모드 (상관없음 / 듀오 / 스쿼드)
  final String mode;

  /// 선호 플레이 스타일 해시태그 (최대 3개)
  final Set<String> tags;

  /// 내 주 포지션
  final String role;

  /// 사용자가 직접 선호를 하나라도 설정했는지
  bool get isCustomized => mode != anyMode || tags.isNotEmpty || role != '올라운더';

  PartyPreferences copyWith({String? mode, Set<String>? tags, String? role}) =>
      PartyPreferences(
        mode: mode ?? this.mode,
        tags: tags ?? this.tags,
        role: role ?? this.role,
      );
}

/// 미션 주기: 일일(매일 06:00 초기화) / 주간(매주 지정 요일 06:00 초기화)
enum MissionPeriod { daily, weekly }

/// 앱 내 [미션함]의 개별 미션 항목 (일일·주간 공용)
class Mission {
  Mission({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.target,
    required this.rewardBoxes,
    required this.icon,
    this.period = MissionPeriod.daily,
    this.progress = 0,
    this.claimed = false,
  });

  final String id;
  final String title;
  final String subtitle;
  final int target;
  final int rewardBoxes;
  final IconData icon;
  final MissionPeriod period;
  int progress;
  bool claimed;

  bool get isCompleted => progress >= target;
  bool get canClaim => isCompleted && !claimed;
}
