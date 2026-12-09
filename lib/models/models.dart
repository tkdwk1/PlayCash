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

/// 매치에서 같은 팀(로스터)으로 플레이한 팀원 1명의 전투 기록
class MatchTeammate {
  const MatchTeammate({
    required this.name,
    this.kills = 0,
    this.assists = 0,
    this.dbnos = 0,
    this.headshotKills = 0,
    this.damage = 0,
    this.survived = Duration.zero,
  });

  final String name;
  final int kills;
  final int assists;
  final int dbnos;
  final int headshotKills;
  final int damage;
  final Duration survived;

  factory MatchTeammate.fromMap(Map<String, dynamic> m) {
    final sec = (m['timeSurvivedSec'] as num?)?.toInt() ??
        (((m['timeSurvivedMin'] as num?)?.toInt() ?? 0) * 60);
    return MatchTeammate(
      name: (m['name'] as String?)?.trim().isNotEmpty == true
          ? (m['name'] as String).trim()
          : '알 수 없음',
      kills: (m['kills'] as num?)?.toInt() ?? 0,
      assists: (m['assists'] as num?)?.toInt() ?? 0,
      dbnos: (m['dbnos'] as num?)?.toInt() ?? 0,
      headshotKills: (m['headshotKills'] as num?)?.toInt() ?? 0,
      damage: (m['damage'] as num?)?.toInt() ?? 0,
      survived: Duration(seconds: sec),
    );
  }
}

/// 공식 PUBG API로 조회·감지된 매치 전적 및 보상 판정 결과 (OP.GG / DAK.GG 전적 + PlayCash 보상 영수증)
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
    this.playMinutesGranted = 0,
    this.partyVerified = false,
    this.rejectReason,
    this.assists = 0,
    this.dbnos = 0,
    this.headshotKills = 0,
    this.longestKill = 0,
    this.totalDistanceM = 0,
    this.heals = 0,
    this.boosts = 0,
    this.teammates = const [],
    this.hasTeammateMeta = false,
    this.isPreSignup = false,
    this.rewardStatus = 'REWARDED',
    this.isCasual = false,
    this.isArcadeOrEvent = false,
    this.verifiedPromoted = false,
    this.platform = 'steam',
    this.pubgName,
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
  final int playMinutesGranted;
  final bool partyVerified;
  final String? rejectReason;

  // OP.GG / DAK.GG 확장 전투 지표 및 로스터 팀원 목록
  final int assists;
  final int dbnos;
  final int headshotKills;
  final int longestKill;
  final int totalDistanceM;
  final int heals;
  final int boosts;
  final List<MatchTeammate> teammates;
  final bool hasTeammateMeta;

  // PlayCash 보상 판정 메타데이터 (가입 전 매치 vs 가입 후 보상 판정)
  final bool isPreSignup;
  final String rewardStatus;
  final bool isCasual;
  final bool isArcadeOrEvent;
  final bool verifiedPromoted;
  final String platform;
  final String? pubgName;

  /// 오늘 플레이시간 게이지에 반영된 정상 매치 여부
  bool get isTimeRecorded =>
      !isPreSignup &&
      (rewardStatus == 'TIME_RECORDED' ||
          rewardStatus == 'REWARDED' ||
          rewardStatus == 'CLAIMABLE' ||
          playMinutesGranted > 0 ||
          boxesAwarded > 0) &&
      survived.inMinutes >= 1;

  /// 보상이 반영되었거나 본인인증 승격이 완료된 매치 여부
  bool get isRewarded =>
      !isPreSignup && (isTimeRecorded || verifiedPromoted);

  static const Map<String, String> _mapNameKo = {
    'Baltic_Main': '에란겔',
    'Erangel_Main': '에란겔',
    'Erangel': '에란겔',
    'Desert_Main': '미라마',
    'Miramar': '미라마',
    'Savage_Main': '사녹',
    'Sanhok': '사녹',
    'DihorOtok_Main': '비켄디',
    'Snow_Main': '비켄디',
    'Vikendi': '비켄디',
    'Tiger_Main': '태이고',
    'Tiger': '태이고',
    'Taego': '태이고',
    '태고': '태이고',
    'Kiki_Main': '데스턴',
    'Deston': '데스턴',
    'Neon_Main': '론도',
    'Rondo': '론도',
    'Summerland_Main': '카라킨',
    'Karakin': '카라킨',
    'Chimera_Main': '파라모',
    'Paramo': '파라모',
    'Heaven_Main': '헤이븐',
    'Haven': '헤이븐',
    'Range_Main': '훈련장',
    'Boardwalk_Main': '아케이드',
    'Italie_Main': '리알토',
  };

  static String normalizeMapName(String? raw) {
    if (raw == null || raw.isEmpty) return '에란겔';
    final trimmed = raw.trim();
    if (_mapNameKo.containsKey(trimmed)) return _mapNameKo[trimmed]!;
    final stripped = trimmed.replaceAll(RegExp(r'_Main$', caseSensitive: false), '');
    return _mapNameKo[stripped] ?? stripped;
  }

  static String normalizeModeName(String? rawMode, {bool isCasual = false}) {
    if (isCasual) return '캐주얼 스쿼드';
    if (rawMode == null || rawMode.isEmpty) return '스쿼드';
    final lower = rawMode.toLowerCase();
    if (lower == 'solo') return '솔로';
    if (lower == 'solo-fpp') return '솔로 FPP';
    if (lower == 'duo') return '듀오';
    if (lower == 'duo-fpp') return '듀오 FPP';
    if (lower == 'squad' || lower == 'normal') return '스쿼드';
    if (lower == 'squad-fpp') return '스쿼드 FPP';
    if (lower == 'tdm') return '팀 데스매치';
    if (lower == 'ibr') return '인텐스 배틀로얄';
    if (lower == 'hotdrop') return '핫 드롭';
    if (lower.contains('bluebomb')) return '블루밤 러시';
    return rawMode;
  }

  factory MatchRecord.fromMap(Map<String, dynamic> d, {String? docId}) {
    final mId = d['matchId'] as String? ?? d['id'] as String? ?? docId ?? '';
    final sec = (d['timeSurvivedSec'] as num?)?.toInt() ??
        (((d['timeSurvivedMin'] as num?)?.toInt() ?? 0) * 60);

    DateTime played = DateTime.now();
    final rawPlayed = d['playedAt'] ?? d['matchCreatedAt'] ?? d['processedAt'];
    if (rawPlayed is DateTime) {
      played = rawPlayed;
    } else if (rawPlayed is String) {
      played = DateTime.tryParse(rawPlayed)?.toLocal() ?? DateTime.now();
    } else if (rawPlayed is num) {
      played = DateTime.fromMillisecondsSinceEpoch(rawPlayed.toInt());
    } else if (rawPlayed != null) {
      // Firestore Timestamp 호환 (dynamic toDate() 호출)
      try {
        played = (rawPlayed as dynamic).toDate() as DateTime;
      } catch (_) {}
    }

    final boxes = (d['boxesGranted'] as num?)?.toInt() ??
        (d['boxesAwarded'] as num?)?.toInt() ??
        0;
    final playMinutesGranted = (d['playMinutesGranted'] as num?)?.toInt() ?? 0;
    final preSignup = d['isPreSignup'] == true || d['rewardStatus'] == 'PRE_SIGNUP';
    final casual = d['isCasual'] == true;
    final matchType = (d['matchType'] as String? ?? '').toLowerCase();
    final arcadeOrEvent = !casual &&
        (d['isArcadeOrEvent'] == true ||
            d['isCustomMatch'] == true ||
            matchType == 'arcade' ||
            matchType == 'event' ||
            matchType == 'seasonal' ||
            matchType == 'custom' ||
            matchType == 'training');
    final promoted = d['verifiedPromoted'] == true;
    final rawStatus = d['rewardStatus'] as String?;
    final status = rawStatus ??
        (preSignup
            ? 'PRE_SIGNUP'
            : (playMinutesGranted > 0 || boxes > 0 || promoted
                ? 'TIME_RECORDED'
                : 'UNDER_1MIN'));

    String? reject = d['rejectReason'] as String?;
    if (reject == null &&
        playMinutesGranted == 0 &&
        boxes == 0 &&
        !promoted &&
        status != 'TIME_RECORDED' &&
        status != 'REWARDED' &&
        status != 'CLAIMABLE') {
      switch (status) {
        case 'PRE_SIGNUP':
          reject = '가입 전 매치';
        case 'UNVERIFIED':
          reject = '본인 인증 전';
        case 'EXCLUDED_MODE':
          reject = arcadeOrEvent ? '아케이드·이벤트 매치 보상 제외' : '캐주얼 모드 보상 제외';
        case 'VERIFIED_ONLY':
          reject = '본인 인증 완료 (캐주얼 보상 제외)';
        case 'EXPIRED':
          reject = '24시간 유효기간 만료';
        case 'UNDER_1MIN':
          reject = '1분 미만 생존';
        case 'UNDER_5MIN':
          reject = '5분 미만 생존';
        case 'DAILY_CAP':
          reject = '일일 한도 도달';
        case 'ABUSE_FLAGGED':
          reject = '비정상 플레이 감지 (보상 보류)';
        case 'BANNED':
          reject = '제재된 계정';
      }
    }

    final rawMap =
        d['rawMapName'] as String? ?? d['mapName'] as String? ?? d['map'] as String?;
    final rawMode =
        d['modeLabel'] as String? ?? d['gameMode'] as String? ?? d['mode'] as String?;

    final hasMatesField = d.containsKey('teammates') && d['teammates'] is List;
    final parsedTeammates = <MatchTeammate>[];
    if (d['teammates'] is List) {
      for (final item in d['teammates'] as List) {
        if (item is Map) {
          parsedTeammates.add(MatchTeammate.fromMap(Map<String, dynamic>.from(item)));
        }
      }
    }

    return MatchRecord(
      id: mId,
      map: normalizeMapName(rawMap),
      mode: normalizeModeName(rawMode, isCasual: casual),
      rank: (d['winPlace'] as num?)?.toInt() ?? (d['rank'] as num?)?.toInt() ?? 99,
      totalTeams: (d['totalTeams'] as num?)?.toInt() ?? 25,
      kills: (d['kills'] as num?)?.toInt() ?? 0,
      damage: (d['damage'] as num?)?.toInt() ?? 0,
      survived: Duration(seconds: sec),
      playedAt: played,
      boxesAwarded: boxes,
      playMinutesGranted: playMinutesGranted > 0
          ? playMinutesGranted
          : ((status == 'TIME_RECORDED' || status == 'REWARDED' || status == 'CLAIMABLE')
              ? (sec ~/ 60)
              : 0),
      partyVerified: d['partyVerified'] == true,
      rejectReason: reject,
      assists: (d['assists'] as num?)?.toInt() ?? 0,
      dbnos: (d['dbnos'] as num?)?.toInt() ?? 0,
      headshotKills: (d['headshotKills'] as num?)?.toInt() ?? 0,
      longestKill: (d['longestKill'] as num?)?.toInt() ?? 0,
      totalDistanceM: (d['totalDistanceM'] as num?)?.toInt() ?? 0,
      heals: (d['heals'] as num?)?.toInt() ?? 0,
      boosts: (d['boosts'] as num?)?.toInt() ?? 0,
      teammates: parsedTeammates,
      hasTeammateMeta: hasMatesField,
      isPreSignup: preSignup,
      rewardStatus: status,
      isCasual: casual,
      isArcadeOrEvent: arcadeOrEvent,
      verifiedPromoted: promoted,
      platform: d['pubgPlatform'] as String? ?? 'steam',
      pubgName: d['pubgName'] as String?,
    );
  }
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
    this.rankPoint,
    this.bestTier,
    this.rankedMode,
    this.isOfficialTier = false,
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

  /// PUBG 공식 경쟁전 랭크 포인트 (RP)
  final int? rankPoint;

  /// 이번 시즌 최고 달성 티어
  final String? bestTier;

  /// 티어 기준 경쟁전 모드 (예: '경쟁전 스쿼드', '경쟁전 스쿼드 FPP')
  final String? rankedMode;

  /// PUBG 공식 API에서 조회된 실제 티어 여부 (true면 로컬 추정 티어로 덮어쓰지 않음)
  final bool isOfficialTier;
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

enum OrderStatus { reviewing, issued, rejected }

class ExchangeOrder {
  ExchangeOrder({
    required this.id,
    required this.card,
    required this.at,
    this.status = OrderStatus.reviewing,
    this.pin,
    this.rejectReason,
    this.reviewedAt,
  });

  final String id;
  final GiftCard card;
  final DateTime at;
  OrderStatus status;
  String? pin;
  String? rejectReason;
  DateTime? reviewedAt;

  factory ExchangeOrder.fromServerMap(
    Map<String, dynamic> map,
    List<GiftCard> catalog,
  ) {
    final cardId = map['cardId']?.toString() ?? '';
    final faceValue = (map['faceValue'] as num?)?.toInt() ?? 5000;
    final brand = map['brand']?.toString() ?? '상품권';
    final card = catalog.firstWhere(
      (c) => c.id == cardId,
      orElse: () => GiftCard(
        id: cardId.isNotEmpty ? cardId : 'custom-$faceValue',
        brand: brand,
        faceValue: faceValue,
        color: const Color(0xFF7A9BFF),
        icon: Icons.card_giftcard,
      ),
    );
    final rawStatus = (map['status']?.toString() ?? 'PENDING').toUpperCase();
    final status = switch (rawStatus) {
      'ISSUED' => OrderStatus.issued,
      'REJECTED' => OrderStatus.rejected,
      _ => OrderStatus.reviewing,
    };
    final created =
        DateTime.tryParse(map['createdAt']?.toString() ?? '') ?? DateTime.now();
    final reviewed = DateTime.tryParse(map['reviewedAt']?.toString() ?? '');
    return ExchangeOrder(
      id: map['id']?.toString() ?? '',
      card: card,
      at: created,
      status: status,
      pin: map['pin']?.toString(),
      rejectReason: map['rejectReason']?.toString(),
      reviewedAt: reviewed,
    );
  }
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
