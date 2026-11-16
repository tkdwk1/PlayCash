import 'dart:math';

import '../models/models.dart';

/// 파티 매칭률 계산 결과의 개별 항목 (티어, 딜량, 태그, 모드, 포지션)
class MatchFactor {
  const MatchFactor({
    required this.label,
    required this.score,
    required this.weight,
    required this.detail,
  });

  final String label;

  /// 0.0 ~ 1.0
  final double score;

  /// 전체 100점 중 이 항목의 배점
  final int weight;

  /// 사용자에게 보여줄 설명 (예: "평균 딜량 비슷함 (312 vs 334)")
  final String detail;
}

class PartyMatchResult {
  const PartyMatchResult({required this.percent, required this.factors});

  /// 0 ~ 100
  final int percent;
  final List<MatchFactor> factors;

  String get label {
    if (percent >= 80) return '찰떡궁합';
    if (percent >= 65) return '잘 맞아요';
    if (percent >= 45) return '무난해요';
    return '스타일이 조금 달라요';
  }
}

/// 내 전적·선호 설정과 파티(파티원 평균)를 비교해 매칭률(%)을 계산합니다.
///
/// 배점: 티어 30 · 딜량 25 · 태그 25 · 모드 10 · 포지션 10 = 100
/// 실서비스에서는 서버에서 계산해 내려줄 수 있도록 순수 함수로 분리해 두었습니다.
class PartyMatch {
  PartyMatch._();

  static const tierWeight = 30;
  static const damageWeight = 25;
  static const tagWeight = 25;
  static const modeWeight = 10;
  static const roleWeight = 10;

  /// 낮은 티어 → 높은 티어 순서
  static const tierOrder = ['브론즈', '실버', '골드', '플래티넘', '크리스탈', '다이아몬드', '마스터'];

  /// "다이아몬드 3" → 숫자 점수. 같은 티어에서는 숫자가 작을수록 높음(1이 최상위).
  static double tierPoints(String tier) {
    final parts = tier.trim().split(RegExp(r'\s+'));
    final idx = tierOrder.indexOf(parts.first);
    final base = (idx < 0 ? 2 : idx) * 5.0; // 모르는 티어는 골드로 간주
    final sub = parts.length > 1 ? int.tryParse(parts[1]) : null;
    final subBonus = sub == null ? 2.0 : (5 - sub.clamp(1, 5)).toDouble();
    return base + subBonus;
  }

  static PartyMatchResult calculate({
    required PlayerStats me,
    required PartyPreferences prefs,
    required PartyPost party,
  }) {
    final members = party.members.isEmpty ? [party.leader] : party.members;

    // 1) 티어: 파티원 평균 티어와의 차이 (1티어 = 5점 차이)
    final myTier = tierPoints(me.tier);
    final partyTier =
        members.map((m) => tierPoints(m.tier)).reduce((a, b) => a + b) / members.length;
    final tierDiff = (myTier - partyTier).abs();
    final tierScore = (1 - tierDiff / 12).clamp(0.0, 1.0);
    final tierDetail = tierDiff < 2.5
        ? '티어가 비슷해요'
        : myTier > partyTier
            ? '내 티어가 조금 더 높아요'
            : '파티 티어가 조금 더 높아요';

    // 2) 딜량: 파티원 평균 딜량과의 비율
    final partyDamage =
        members.map((m) => m.avgDamage).reduce((a, b) => a + b) / members.length;
    final hi = max(me.avgDamage.toDouble(), partyDamage);
    final lo = min(me.avgDamage.toDouble(), partyDamage);
    final damageRatio = hi <= 0 ? 1.0 : lo / hi;
    final damageScore = pow(damageRatio, 1.2).toDouble();
    final damageDetail =
        '평균 딜량 ${me.avgDamage} vs 파티 ${partyDamage.round()}';

    // 3) 태그: 내 선호 태그 중 파티 태그와 겹치는 비율
    final double tagScore;
    final String tagDetail;
    if (prefs.tags.isEmpty) {
      tagScore = 0.6; // 선호 미설정 시 중립
      tagDetail = '선호 태그 미설정';
    } else {
      final common = prefs.tags.where(party.tags.contains).toList();
      tagScore = max(0.1, common.length / prefs.tags.length);
      tagDetail = common.isEmpty ? '겹치는 태그 없음' : '${common.join(' ')} 일치';
    }

    // 4) 모드
    final modeOk = prefs.mode == PartyPreferences.anyMode || prefs.mode == party.mode;
    final modeScore = modeOk ? 1.0 : 0.2;
    final modeDetail = prefs.mode == PartyPreferences.anyMode
        ? '모드 상관없음'
        : modeOk
            ? '선호 모드(${party.mode}) 일치'
            : '선호 모드는 ${prefs.mode}';

    // 5) 포지션: 파티에 없는 포지션이면 보완 효과
    final double roleScore;
    final String roleDetail;
    if (prefs.role == '올라운더') {
      roleScore = 0.8;
      roleDetail = '올라운더는 어느 파티든 무난해요';
    } else if (members.any((m) => m.mainRole.contains(prefs.role))) {
      roleScore = 0.5;
      roleDetail = '이미 ${prefs.role} 포지션이 있어요';
    } else {
      roleScore = 1.0;
      roleDetail = '파티에 없는 ${prefs.role} 포지션을 채워줘요';
    }

    final factors = [
      MatchFactor(label: '티어', score: tierScore, weight: tierWeight, detail: tierDetail),
      MatchFactor(label: '딜량', score: damageScore, weight: damageWeight, detail: damageDetail),
      MatchFactor(label: '태그', score: tagScore, weight: tagWeight, detail: tagDetail),
      MatchFactor(label: '모드', score: modeScore, weight: modeWeight, detail: modeDetail),
      MatchFactor(label: '포지션', score: roleScore, weight: roleWeight, detail: roleDetail),
    ];
    final total = factors.fold<double>(0, (sum, f) => sum + f.score * f.weight);
    return PartyMatchResult(percent: total.round().clamp(0, 100), factors: factors);
  }
}
