import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/economy.dart';
import '../data/mock_data.dart';
import '../data/pubg_quiz_data.dart';
import '../models/models.dart';
import '../models/steam_profile.dart';
import '../repositories/repositories.dart';
import '../services/analytics_service.dart';
import '../services/box_reward_service.dart';
import '../services/fcm_service.dart';
import '../theme/app_theme.dart';
import '../utils/party_match.dart';
import '../utils/reset_cycle.dart';

/// 일반 상자 개봉 결과
class BoxOpenResult {
  const BoxOpenResult({
    required this.points,
    required this.goldenDropped,
    required this.adOffered,
    required this.popupAd,
  });

  final int points;
  final bool goldenDropped;

  /// 팝업 광고 노출 여부 (확률)
  final bool popupAd;

  /// 3.4 매회 개봉마다 확률적으로 제안되는 선택형 보너스 광고 여부
  final bool adOffered;
}

/// 보상형 광고 1회로 최대 5개 일괄 개봉/수령 결과
class BatchRewardResult {
  const BatchRewardResult({
    required this.count,
    required this.totalPoints,
    required this.goldenDroppedCount,
    required this.perItemPoints,
  });

  final int count;
  final int totalPoints;
  final int goldenDroppedCount;
  final List<int> perItemPoints;
}

/// 일일 배그 OX 퀴즈 풀이 결과
class QuizAnswerResult {
  const QuizAnswerResult({
    required this.question,
    required this.selectedAnswer,
    required this.isCorrect,
    required this.points,
    required this.goldenDropped,
    required this.adOffered,
    required this.popupAd,
  });

  final PubgQuizQuestion question;
  final bool selectedAnswer;
  final bool isCorrect;
  final int points;
  final bool goldenDropped;
  final bool adOffered;
  final bool popupAd;

  BoxOpenResult toBoxOpenResult() => BoxOpenResult(
        points: points,
        goldenDropped: goldenDropped,
        adOffered: adOffered,
        popupAd: popupAd,
      );
}

/// 일일 출석 룰렛 추첨 결과
class DailyAttendanceSpinResult {
  const DailyAttendanceSpinResult({
    required this.index,
    required this.points,
    required this.streak,
    required this.specialTicketDropped,
  });

  final int index;
  final int points;
  final int streak;
  final bool specialTicketDropped;
}

/// 게임 종료 시 정산(몰아보기) 데이터
class Settlement {
  const Settlement({
    required this.match,
    required this.addedPlayMinutes,
    required this.newlyCompletedMissions,
    required this.boosted,
  });

  final MatchRecord match;
  final int addedPlayMinutes;
  final int newlyCompletedMissions;
  final bool boosted;

  int get total => addedPlayMinutes;
}

/// 앱 전체 상태. 실제 서비스에서는 백엔드 API 호출로 대체됩니다.
/// (보상 계산은 반드시 서버에서 해야 함 - 클라이언트는 표시만)
class AppState extends ChangeNotifier {
  AppState({
    AuthRepository? authRepository,
    BoxRewardService? boxRewardService,
    DateTime Function()? clock,
  })  : authRepository = authRepository ?? _defaultAuthRepository(),
        boxRewardService = boxRewardService ?? _defaultBoxRewardService(),
        _clock = clock ?? DateTime.now {
    final now = _now();
    _dailyStart = ResetCycle.dailyPeriodStart(now);
    _weeklyStart = ResetCycle.weeklyPeriodStart(now);
  }

  static AuthRepository _defaultAuthRepository() {
    try {
      return FirebaseAuthRepository();
    } catch (_) {
      return MockAuthRepository();
    }
  }

  static BoxRewardService _defaultBoxRewardService() {
    try {
      return BoxRewardService();
    } catch (_) {
      return BoxRewardService.mock();
    }
  }

  final AuthRepository authRepository;
  final BoxRewardService boxRewardService;
  final _rng = Random();

  // ── 시계 · 일일/주간 초기화 주기 (KST 06:00 기준) ──
  final DateTime Function() _clock;

  /// 데모 도구('하루 경과', '일주일 경과')용 가상 시간 오프셋
  Duration _debugTimeOffset = Duration.zero;
  late DateTime _dailyStart;
  late DateTime _weeklyStart;
  Timer? _resetWatcher;

  DateTime _now() => _clock().add(_debugTimeOffset);

  /// 다음 일일 초기화 시점 (일일 미션·시간 보상 한도·출석 초기화)
  DateTime get nextDailyReset => ResetCycle.nextDailyReset(_now());

  /// 다음 주간 미션 초기화 시점
  DateTime get nextWeeklyReset => ResetCycle.nextWeeklyReset(_now());

  Duration get timeUntilDailyReset => nextDailyReset.difference(_now());
  Duration get timeUntilWeeklyReset => nextWeeklyReset.difference(_now());

  /// 직전 만료 처리 때 유효기간(24시간)이 지나 소멸한 상자 수 (일반+황금)
  int lastExpiredBoxes = 0;

  // ── 계정 ──
  bool phoneVerified = false;
  String? userName;
  String? phone;
  PubgPlatform pubgPlatform = PubgPlatform.steam;
  String? steamId;
  String? steamName;
  String? steamAvatarUrl;
  SteamProfile? steamProfile;
  String? kakaoId;
  String? kakaoName;
  String? pubgNickname;

  /// 정식 본인 소유 인증 완료 여부 (캐주얼 모드 5분 생존 매치 완료 시 true)
  bool ownershipVerified = false;

  /// 유저 권한 ('user' | 'admin') — Firestore users/{uid}.role 서버 기준 동기화
  String userRole = 'user';
  bool get isAdmin => userRole == 'admin';

  /// 캐주얼 모드 5분 본인 인증 타임어택 (30분 유효기간) 시작 시점
  DateTime? casualVerificationStartedAt;
  static const Duration casualVerificationWindow = Duration(minutes: 30);

  /// 캐주얼 모드 인증 타이머 진행 중인지 여부
  bool get isCasualVerifying {
    final start = casualVerificationStartedAt;
    if (start == null || ownershipVerified) return false;
    return _now().difference(start) < casualVerificationWindow;
  }

  /// 캐주얼 모드 인증 타이머 남은 시간
  Duration get casualVerificationTimeLeft {
    final start = casualVerificationStartedAt;
    if (start == null) return Duration.zero;
    final diff = casualVerificationWindow - _now().difference(start);
    return diff.isNegative ? Duration.zero : diff;
  }

  /// 1단계 즉시 검증: Steam 최근 2주 플레이시간 ↔ PUBG 최근 14일 매치 시간 대조
  bool playtimeCrossChecked = false;

  /// 2단계 자동 확정: 가입 후 첫 매치 플레이 시 Steam 세션/증가분 ↔ PUBG 매치 시각 교차검증
  bool firstMatchCrossChecked = false;
  PlayerStats? myStats;

  String? username; // 가입 아이디

  /// 플랫폼(스팀 또는 카카오) 연동 완료 여부
  bool get isPlatformLinked => pubgPlatform == PubgPlatform.kakao
      ? kakaoId != null
      : steamId != null;

  /// 가입(전화인증 + 계정생성 + 플랫폼연동 + 닉네임 입력) 완료 시 홈 화면 진입 가능 (인증 전에는 기능 제한)
  bool get onboarded => phoneVerified && isPlatformLinked && pubgNickname != null;

  // ── 포인트/상자 ──
  int points = 0;
  /// 매치 생존 5분당 받는 시간 보상 상자 (일일 최대 20개 한도)
  int todayBoxesEarned = 0;
  /// 일일 미션으로 받은 상자 (시간 보상 20개 한도에 영향받지 않고 별도 지급)
  int todayMissionBoxesEarned = 0;
  /// 보유 상자별 소멸 시각 (받은 시점 + 24시간, 오래된 순). 상자 1개 = 원소 1개
  final List<DateTime> _normalBoxExpiries = [];
  final List<DateTime> _goldenBoxExpiries = [];

  /// 유효기간이 남은 일반 상자 수
  int get normalBoxes => _validCount(_normalBoxExpiries);

  /// 유효기간이 남은 황금상자 수
  int get goldenBoxes => _validCount(_goldenBoxExpiries);

  int _validCount(List<DateTime> expiries) {
    final now = _now();
    return expiries.where((e) => e.isAfter(now)).length;
  }

  /// 가장 먼저 소멸하는 상자의 소멸 시각 (보유 상자 없으면 null)
  DateTime? get nextBoxExpiry {
    final now = _now();
    final valid = [..._normalBoxExpiries, ..._goldenBoxExpiries]
        .where((e) => e.isAfter(now))
        .toList()
      ..sort();
    return valid.isEmpty ? null : valid.first;
  }

  /// 가장 먼저 소멸하는 상자까지 남은 시간
  Duration? get timeUntilNextBoxExpiry => nextBoxExpiry?.difference(_now());

  /// 현재 시각 (디버그 시간 이동 반영) — UI에서 남은 유효기간 계산용
  DateTime get now => _now();

  /// 유효한 일반 상자별 소멸 시각 (빠른 순)
  List<DateTime> get normalBoxExpiryList => _validSorted(_normalBoxExpiries);

  /// 유효한 황금상자별 소멸 시각 (빠른 순)
  List<DateTime> get goldenBoxExpiryList => _validSorted(_goldenBoxExpiries);

  List<DateTime> _validSorted(List<DateTime> expiries) {
    final now = _now();
    return expiries.where((e) => e.isAfter(now)).toList()..sort();
  }

  /// 소멸 임박(남은 시간 ≤ [Economy.boxExpiryWarning]) 상자 수 (일반+황금)
  int get boxesExpiringSoon {
    final now = _now();
    final limit = now.add(Economy.boxExpiryWarning);
    return [..._normalBoxExpiries, ..._goldenBoxExpiries]
        .where((e) => e.isAfter(now) && !e.isAfter(limit))
        .length;
  }

  /// 가장 먼저 소멸하는 시각에 함께 사라지는 상자 수 (같은 시점에 받은 상자 묶음)
  int get boxesExpiringNext {
    final next = nextBoxExpiry;
    if (next == null) return 0;
    return [..._normalBoxExpiries, ..._goldenBoxExpiries]
        .where((e) => e == next)
        .length;
  }

  void _addBoxes(List<DateTime> expiries, int count) {
    final expiry = _now().add(Economy.boxLifetime);
    for (var i = 0; i < count; i++) {
      expiries.add(expiry);
    }
    _persistSession();
  }

  /// 유효기간 지난 상자 제거. 제거된 개수 반환 (로컬 + 서버 Firestore 영구 동기화)
  int _purgeExpiredBoxes() {
    final now = _now();
    final before = _normalBoxExpiries.length + _goldenBoxExpiries.length;
    _normalBoxExpiries.removeWhere((e) => !e.isAfter(now));
    _goldenBoxExpiries.removeWhere((e) => !e.isAfter(now));
    final removed = before - _normalBoxExpiries.length - _goldenBoxExpiries.length;
    if (removed > 0) {
      lastExpiredBoxes = removed;
      _persistSession();
      _syncPurgedInventoryToServer();
    }
    return removed;
  }

  /// 소멸된 상자를 서버 Firestore(`currentBoxes`, `normalBoxExpiries` 등)에도 영구 반영해
  /// 앱 재실행 시 소멸된 상자가 다시 부활하지 않도록 동기화
  void _syncPurgedInventoryToServer() {
    if (boxRewardService.isMock) return;
    _pendingBoxOps++;
    final invPayload = _inventorySyncPayload();
    final boxSnap = _normalBoxExpiries.length;
    final goldenSnap = _goldenBoxExpiries.length;
    unawaited(_runSerializedServerCall(() async {
      try {
        await boxRewardService.syncDemoActionOnServer('sync_inventory_purge', {
          'currentBoxes': boxSnap,
          'currentGoldenBoxes': goldenSnap,
          ...invPayload,
        });
      } catch (e) {
        debugPrint('[AppState] background box purge sync error: $e');
      } finally {
        _pendingBoxOps = max(0, _pendingBoxOps - 1);
      }
    }));
  }
  int openedCount = 0;
  int popupAdsShown = 0;

  // ── AdMob 전면(팝업) 광고 45초 쿨다운 보호 & 5개 일괄 수령 ──
  DateTime? lastPopupAdShownAt;
  int claimsSinceLastPopupAd = 0;

  /// 마지막 전면 광고 이후 남은 45초 쿨다운 시간
  Duration get popupAdCooldownRemaining {
    final last = lastPopupAdShownAt;
    if (last == null) return Duration.zero;
    final elapsed = _now().difference(last);
    final limit = Duration(seconds: Economy.popupAdCooldownSeconds);
    if (elapsed >= limit || elapsed.isNegative) return Duration.zero;
    return limit - elapsed;
  }

  /// 현재 AdMob 전면 광고 45초 쿨다운 중인지 여부
  bool get isPopupAdOnCooldown => popupAdCooldownRemaining > Duration.zero;

  /// 무료 1개씩 연속 수령/개봉이 쿨다운으로 일시 제한되었는지 여부
  /// (45초 쿨다운 동안 3회까지 허용, 4회차부터는 쿨다운 대기 또는 광고 1회 5개 일괄 수령 유도)
  bool get isFreeClaimOnCooldown =>
      isPopupAdOnCooldown &&
      claimsSinceLastPopupAd >= Economy.freeClaimsPerAdCycle;

  /// 남은 무료 수령 쿨다운(초, 올림)
  int get freeClaimCooldownSeconds {
    final rem = popupAdCooldownRemaining;
    if (rem <= Duration.zero) return 0;
    return (rem.inMilliseconds / 1000).ceil();
  }

  /// 광고 1회로 한 번에 개봉 가능한 보급상자 개수 (최대 5개)
  int get nextBatchBoxCount => min(normalBoxes, Economy.batchClaimMaxCount);

  /// 광고 1회로 한 번에 수령 가능한 5분 플레이 보상 개수 (최대 5개)
  int get nextBatchPlayStepCount =>
      min(claimablePlayRewardCount, Economy.batchClaimMaxCount);

  /// AdMob 45초 전면 광고 쿨다운을 엄격히 준수하며 팝업 광고 노출 여부 판정
  bool _rollPopupAdWithCooldown() {
    claimsSinceLastPopupAd++;
    if (isPopupAdOnCooldown) {
      return false;
    }
    final shouldShow = claimsSinceLastPopupAd >= Economy.freeClaimsPerAdCycle ||
        _rng.nextDouble() < Economy.runtimePopupAdChance;
    if (shouldShow) {
      popupAdsShown++;
      lastPopupAdShownAt = _now();
      claimsSinceLastPopupAd = 0;
    }
    return shouldShow;
  }
  final List<RewardLog> logs = [];

  /// 오늘 누적 플레이시간(분) — 매일 06:00 KST 초기화
  int todayPlayMinutes = 0;

  /// 오늘 5분 단위 게이지에서 이미 수령한 스텝 번호 (1 = 5분, 2 = 10분, ...)
  final Set<int> claimedPlaySteps = <int>{};

  /// 오늘 플레이시간·수령 스텝이 속한 일일 주기 키
  String todayPlayCycleKey = '';

  /// 영상 광고 시청으로 확장된 오늘 플레이시간 보상 추가 한도(분) — 최대 +75분 (25분 × 3회, 매일 06:00 KST 초기화)
  int dailyExtraPlayMinutes = 0;
  String dailyExtraPlayMinutesCycleKey = '';

  int get effectiveDailyExtraPlayMinutes {
    final curKey = _cycleKey(_dailyStart);
    return dailyExtraPlayMinutesCycleKey == curKey ? dailyExtraPlayMinutes : 0;
  }

  /// 오늘 영상 광고로 플레이시간 한도를 확장한 횟수 (0~3회)
  int get dailyExtraPlayExpandUsed =>
      effectiveDailyExtraPlayMinutes ~/ Economy.dailyExtraPlayMinutesBonus;

  /// 오늘 남은 영상 광고 플레이시간 확장 횟수 (3~0회)
  int get dailyExtraPlayExpandRemaining =>
      max(0, Economy.dailyExtraPlayMinutesMaxCount - dailyExtraPlayExpandUsed);

  /// 현재 적용 중인 일일 플레이시간 보상 최대 한도(분) (기본 100분 + 광고 확장 최대 +75분 = 175분)
  int get effectiveDailyPlayMinutesCap =>
      Economy.runtimeDailyPlayMinutesCap + effectiveDailyExtraPlayMinutes;

  /// 오늘 아직 영상 광고로 플레이시간 한도(+25분)를 확장할 수 있는지 여부 (하루 최대 3회)
  bool get canExpandDailyPlayMinutes =>
      dailyExtraPlayExpandUsed < Economy.dailyExtraPlayMinutesMaxCount;

  /// 오늘 누적 플레이시간 중 보상 한도 내에 해당하는 인정 시간(분)
  int get cappedTodayPlayMinutes =>
      min(todayPlayMinutes, effectiveDailyPlayMinutesCap);

  /// 게이지 트랙에 표시할 총 5분 구간 수 (기본 20개 = 100분, 확장 시 25개 = 125분)
  int get totalPlayRewardSteps =>
      effectiveDailyPlayMinutesCap ~/ Economy.runtimeMinutesPerBox;

  /// 현재까지 해금된 5분 보상 구간 수
  int get unlockedPlayRewardSteps =>
      cappedTodayPlayMinutes ~/ Economy.runtimeMinutesPerBox;

  bool isPlayStepUnlocked(int step) =>
      step >= 1 && step <= unlockedPlayRewardSteps;

  bool isPlayStepClaimed(int step) => claimedPlaySteps.contains(step);

  bool canClaimPlayStep(int step) =>
      isPlayStepUnlocked(step) && !isPlayStepClaimed(step);

  /// 지금 게이지에서 바로 수령할 수 있는 5분 보상 개수
  int get claimablePlayRewardCount {
    var count = 0;
    for (var step = 1; step <= unlockedPlayRewardSteps; step++) {
      if (!claimedPlaySteps.contains(step)) count++;
    }
    return count;
  }

  /// 보급상자 일일 한도 (데모 및 미션 상자 호환용)
  int get effectiveDailyBoxCap => Economy.runtimeDailyBoxCap;

  int get remainingDailyBoxes =>
      max(0, effectiveDailyBoxCap - todayBoxesEarned);

  /// 오늘 획득한 총 상자 수 (미션 보급상자 등)
  int get totalBoxesEarnedToday => todayBoxesEarned + todayMissionBoxesEarned;

  // ── 일일 미션함 · 주간 미션함 ──
  List<Mission> dailyMissions = MockData.dailyMissions();
  List<Mission> weeklyMissions = MockData.weeklyMissions();

  /// 이번 주 주간 미션으로 받은 상자
  int weekMissionBoxesEarned = 0;

  /// 주간 '5일 플레이' 집계용: 마지막으로 매치를 완주한 일일 주기 시작 시점
  DateTime? _lastPlayedDayStart;

  /// 주간 '일일 미션 올클리어' 집계용: 오늘 이미 1회 집계했는지
  bool _dailyClearCounted = false;

  Iterable<Mission> get _allMissions => [...dailyMissions, ...weeklyMissions];

  int get claimableMissionCount =>
      _allMissions.where((m) => m.canClaim).length;

  /// 지금 수령 가능한 미션 상자 합계 (일일 + 주간)
  int get claimableMissionBoxes => _allMissions
      .where((m) => m.canClaim)
      .fold(0, (total, m) => total + m.rewardBoxes);

  int claimableBoxesFor(MissionPeriod period) => _allMissions
      .where((m) => m.period == period && m.canClaim)
      .fold(0, (total, m) => total + m.rewardBoxes);

  // ── 출석 룰렛 & 특별 룰렛 ──
  DateTime? lastAttendance;
  int attendanceStreak = 0;
  int rouletteTickets = 0;
  int dailyAdRouletteUsed = 0;
  String dailyAdRouletteCycleKey = '';

  /// 오늘(06:00 기준 일일 주기) 출석했는지
  bool get attendedToday {
    final l = lastAttendance;
    return l != null && !l.isBefore(_dailyStart);
  }

  /// 오늘(06:00 KST 초기화 기준) 영상 광고 시청 후 룰렛 추가 회전 사용 횟수
  int get effectiveDailyAdRouletteUsed {
    final curKey = _cycleKey(_dailyStart);
    return dailyAdRouletteCycleKey == curKey ? dailyAdRouletteUsed : 0;
  }

  /// 오늘(06:00 KST 초기화 기준) 남은 영상 광고 추가 룰렛 횟수 (최대 2회)
  int get dailyAdRouletteRemaining =>
      max(0, Economy.dailyAdRouletteCap - effectiveDailyAdRouletteUsed);

  /// 오늘 무료 1회 출석 룰렛 가능 여부
  bool get canSpinFreeDailyRoulette => !attendedToday;

  /// 오늘 영상 광고 추가 룰렛 가능 여부 (무료 1회 사용 후 하루 최대 2회)
  bool get canSpinAdDailyRoulette =>
      attendedToday && dailyAdRouletteRemaining > 0;

  // ── 일일 배그 OX 퀴즈 (기본 1회 + 광고 추가 1회 = 최대 2회, 매일 06:00 KST 초기화) ──
  int dailyQuizPlayed = 0;
  int dailyQuizAdUnlocked = 0;
  String dailyQuizCycleKey = '';
  final List<String> recentQuizIds = [];
  PubgQuizQuestion? currentQuiz;
  QuizAnswerResult? lastQuizResult;

  int get effectiveDailyQuizPlayed {
    final curKey = _cycleKey(_dailyStart);
    return dailyQuizCycleKey == curKey ? dailyQuizPlayed : 0;
  }

  int get effectiveDailyQuizAdUnlocked {
    final curKey = _cycleKey(_dailyStart);
    return dailyQuizCycleKey == curKey ? dailyQuizAdUnlocked : 0;
  }

  /// 오늘 풀 수 있는 총 퀴즈 횟수 (기본 1 + 광고 해금 0~1)
  int get dailyQuizTotalLimit =>
      Economy.dailyQuizFreeCap + effectiveDailyQuizAdUnlocked;

  /// 지금 바로 퀴즈를 풀 수 있는지 여부
  bool get canAnswerDailyQuiz =>
      effectiveDailyQuizPlayed < dailyQuizTotalLimit;

  /// 광고를 보고 하루 최대 1회 추가 퀴즈를 해금할 수 있는지 여부
  bool get canUnlockExtraQuizWithAd =>
      !canAnswerDailyQuiz &&
      effectiveDailyQuizAdUnlocked < Economy.dailyQuizAdExtraCap;

  /// 오늘 퀴즈(기본+광고 추가)를 모두 완료했는지 여부
  bool get isDailyQuizAllDone =>
      !canAnswerDailyQuiz && !canUnlockExtraQuizWithAd;

  /// 현재 표시할 랜덤 배그 OX 퀴즈 반환 (최근 풀이 문항 중복 방지)
  PubgQuizQuestion getActiveQuiz() {
    _applyResetsIfNeeded();
    if (currentQuiz != null) return currentQuiz!;
    currentQuiz = _pickNextRandomQuiz();
    return currentQuiz!;
  }

  PubgQuizQuestion _pickNextRandomQuiz() {
    final all = PubgQuizData.questions;
    final recentSet = recentQuizIds.toSet();
    final candidates = all.where((q) => !recentSet.contains(q.id)).toList();
    final pool = candidates.isNotEmpty ? candidates : all;
    return pool[_rng.nextInt(pool.length)];
  }

  // ── 게임 세션 (매치 감지 시뮬레이션) ──
  bool isPlaying = false;
  int sessionMinutes = 0;
  int queuedTimeBoxes = 0; // 게임 중 큐 적립 (생존 5분당 1개)
  int _minuteCounter = 0;
  Timer? _sessionTimer;
  final List<MatchRecord> matches = [];

  // ── 파티 ──
  final List<PartyPost> parties = MockData.parties();
  PartyPost? joinedParty;
  final List<PlayerStats> incomingRequests = [];

  bool get boosterActive => joinedParty != null && joinedParty!.currentMembers >= 2;

  /// 파티 매칭용 내 선호 설정 (모드·태그·포지션)
  PartyPreferences partyPreferences = const PartyPreferences();

  void savePartyPreferences(PartyPreferences prefs) {
    partyPreferences = prefs;
    notifyListeners();
  }

  /// 내 전적·선호와 파티의 매칭률. 온보딩 전(myStats 없음)이면 null
  PartyMatchResult? matchFor(PartyPost party) {
    final me = myStats;
    if (me == null) return null;
    return PartyMatch.calculate(me: me, prefs: partyPreferences, party: party);
  }

  // ── 앱 테마 설정 (기본: 화이트 모드, 설정에서 다크 모드 전환) ──
  bool isDarkMode = false;

  Future<void> setDarkMode(bool value) async {
    if (isDarkMode == value) return;
    isDarkMode = value;
    AppColors.setDarkMode(value);
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefDarkMode, value);
    } catch (_) {}
  }

  // ── 앱 알림 설정 (푸시 알림 · 알람 팝업 · 진동 알람) ──
  bool pushEnabled = true;
  bool alarmPopupEnabled = true;
  bool alarmVibrationEnabled = true;

  Future<void> setPushEnabled(bool value) async {
    if (pushEnabled == value) return;
    pushEnabled = value;
    await _saveAndSyncNotificationSettings(
      prefKey: _prefPushEnabled,
      prefValue: value,
    );
  }

  Future<void> setAlarmPopupEnabled(bool value) async {
    if (alarmPopupEnabled == value) return;
    alarmPopupEnabled = value;
    await _saveAndSyncNotificationSettings(
      prefKey: _prefAlarmPopupEnabled,
      prefValue: value,
    );
  }

  Future<void> setAlarmVibrationEnabled(bool value) async {
    if (alarmVibrationEnabled == value) return;
    alarmVibrationEnabled = value;
    if (value) {
      unawaited(triggerAlarmHaptic());
    }
    await _saveAndSyncNotificationSettings(
      prefKey: _prefAlarmVibrationEnabled,
      prefValue: value,
    );
  }

  Future<void> _saveAndSyncNotificationSettings({
    required String prefKey,
    required bool prefValue,
  }) async {
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(prefKey, prefValue);
    } catch (_) {}
    if (!boxRewardService.isMock) {
      unawaited(FcmService.ensureAndroidChannels());
      unawaited(
        FcmService.syncNotificationSettingsToCloud(
          pushEnabled: pushEnabled,
          popupEnabled: alarmPopupEnabled,
          vibrationEnabled: alarmVibrationEnabled,
        ),
      );
    }
  }

  /// 진동 알람 설정이 켜져 있을 때만 가벼운 기기 진동/햅틱 피드백 실행
  Future<void> triggerAlarmHaptic() async {
    if (!alarmVibrationEnabled) return;
    try {
      await HapticFeedback.mediumImpact();
    } catch (_) {}
  }

  // ── 스토어 ──
  final List<ExchangeOrder> orders = [];

  // ════════════════════════════════════════
  // 세션 복원 & 영구 보존 (SharedPreferences)
  // ════════════════════════════════════════

  static const _prefDarkMode = 'playcash_dark_mode';
  static const _prefPushEnabled = 'playcash_push_enabled';
  static const _prefAlarmPopupEnabled = 'playcash_alarm_popup_enabled';
  static const _prefAlarmVibrationEnabled = 'playcash_alarm_vibration_enabled';
  static const prefSaveId = 'playcash_save_id';
  static const prefSavedLoginId = 'playcash_saved_login_id';
  static const prefAutoLogin = 'playcash_auto_login';
  static const _prefAutoLoginPassword = 'playcash_auto_login_pw';

  /// 로그인 화면의 '아이디 저장' / '자동 로그인' 선택을 반영
  Future<void> saveLoginPreferences({
    required bool saveId,
    required bool autoLogin,
    required String username,
    String? password,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(prefSaveId, saveId);
      await prefs.setBool(prefAutoLogin, autoLogin);
      if (saveId || autoLogin) {
        await prefs.setString(prefSavedLoginId, username);
      } else {
        await prefs.remove(prefSavedLoginId);
      }
      if (autoLogin && password != null && password.isNotEmpty) {
        await prefs.setString(_prefAutoLoginPassword, password);
      } else {
        await prefs.remove(_prefAutoLoginPassword);
      }
    } catch (_) {}
  }
  static const _prefPhoneVerified = 'playcash_phone_verified';
  static const _prefUserName = 'playcash_user_name';
  static const _prefPhone = 'playcash_phone';
  static const _prefPubgPlatform = 'playcash_pubg_platform';
  static const _prefSteamId = 'playcash_steam_id';
  static const _prefSteamName = 'playcash_steam_name';
  static const _prefSteamAvatar = 'playcash_steam_avatar';
  static const _prefKakaoId = 'playcash_kakao_id';
  static const _prefKakaoName = 'playcash_kakao_name';
  static const _prefPubgNickname = 'playcash_pubg_nickname';
  static const _prefOwnershipVerified = 'playcash_ownership_verified';
  static const _prefUserRole = 'playcash_user_role';
  static const _prefCasualVerifyingStartedAt = 'playcash_casual_started_at';
  static const _prefPoints = 'playcash_points';
  static const _prefTodayBoxes = 'playcash_today_boxes';
  static const _prefTodayMissionBoxes = 'playcash_today_mission_boxes';
  static const _prefNormalBoxExpiries = 'playcash_normal_box_expiries';
  static const _prefGoldenBoxExpiries = 'playcash_golden_box_expiries';
  static const _prefLastAttendance = 'playcash_last_attendance';
  static const _prefAttendanceStreak = 'playcash_attendance_streak';
  static const _prefRouletteTickets = 'playcash_roulette_tickets';
  static const _prefDailyAdRouletteUsed = 'playcash_daily_ad_roulette_used';
  static const _prefDailyAdRouletteCycleKey =
      'playcash_daily_ad_roulette_cycle_key';
  static const _prefTodayPlayMinutes = 'playcash_today_play_minutes';
  static const _prefClaimedPlaySteps = 'playcash_claimed_play_steps';
  static const _prefTodayPlayCycleKey = 'playcash_today_play_cycle_key';
  static const _prefDailyExtraPlayMinutes = 'playcash_daily_extra_play_minutes';
  static const _prefDailyExtraPlayMinutesCycleKey =
      'playcash_daily_extra_play_minutes_cycle_key';
  static const _prefDailyQuizPlayed = 'playcash_daily_quiz_played';
  static const _prefDailyQuizAdUnlocked = 'playcash_daily_quiz_ad_unlocked';
  static const _prefDailyQuizCycleKey = 'playcash_daily_quiz_cycle_key';
  static const _prefRecentQuizIds = 'playcash_recent_quiz_ids';
  static const _prefLastPopupAdAt = 'playcash_last_popup_ad_at';
  static const _prefClaimsSincePopupAd = 'playcash_claims_since_popup_ad';
  static const _prefFirebaseUid = 'playcash_firebase_uid';
  static const _prefUsername = 'playcash_username';
  static const _prefLogs = 'playcash_reward_logs';
  static const _prefDailyMissions = 'playcash_daily_missions';
  static const _prefWeeklyMissions = 'playcash_weekly_missions';
  static const _prefDailyCycleKey = 'playcash_daily_cycle_key';
  static const _prefWeeklyCycleKey = 'playcash_weekly_cycle_key';
  static const _prefPubgTier = 'playcash_pubg_tier';
  static const _prefPubgRp = 'playcash_pubg_rp';
  static const _prefPubgBestTier = 'playcash_pubg_best_tier';
  static const _prefPubgRankedMode = 'playcash_pubg_ranked_mode';

  String _cycleKey(DateTime dt) {
    // dt는 UTC 시점이므로 KST 벽시계 오프셋(+9시간)을 더해 정확한 한국 날짜 키 생성 (서버 getDailyPeriodKey와 동일 일치)
    final kst = dt.toUtc().add(Economy.resetTimeZoneOffset);
    return '${kst.year}-${kst.month.toString().padLeft(2, '0')}-${kst.day.toString().padLeft(2, '0')}';
  }

  Map<String, dynamic> _missionsToMap(List<Mission> list) => {
        for (final m in list)
          m.id: {'progress': m.progress, 'claimed': m.claimed},
      };

  void _applyMissionMap(List<Mission> target, Map<String, dynamic>? raw) {
    if (raw == null) return;
    for (final m in target) {
      final entry = raw[m.id];
      if (entry is Map) {
        final p = (entry['progress'] as num?)?.toInt() ?? 0;
        final c = entry['claimed'] == true;
        m.progress = min(m.target, max(m.progress, p));
        if (c) m.claimed = true;
      }
    }
  }

  Map<String, dynamic> _inventorySyncPayload() => {
        'normalBoxExpiries':
            _normalBoxExpiries.map((e) => e.toIso8601String()).toList(),
        'goldenBoxExpiries':
            _goldenBoxExpiries.map((e) => e.toIso8601String()).toList(),
        'todayBoxesEarned': todayBoxesEarned,
      };

  Map<String, dynamic> _missionSyncPayload() => {
        'dailyProgress': _missionsToMap(dailyMissions),
        'weeklyProgress': _missionsToMap(weeklyMissions),
      };

  void _resetAccountDataOnly() {
    points = 0;
    todayBoxesEarned = 0;
    todayMissionBoxesEarned = 0;
    weekMissionBoxesEarned = 0;
    openedCount = 0;
    popupAdsShown = 0;
    lastPopupAdShownAt = null;
    claimsSinceLastPopupAd = 0;
    attendanceStreak = 0;
    rouletteTickets = 0;
    dailyAdRouletteUsed = 0;
    dailyAdRouletteCycleKey = '';
    todayPlayMinutes = 0;
    claimedPlaySteps.clear();
    todayPlayCycleKey = '';
    dailyExtraPlayMinutes = 0;
    dailyExtraPlayMinutesCycleKey = '';
    dailyQuizPlayed = 0;
    dailyQuizAdUnlocked = 0;
    dailyQuizCycleKey = '';
    recentQuizIds.clear();
    currentQuiz = null;
    lastQuizResult = null;
    lastAttendance = null;
    _normalBoxExpiries.clear();
    _goldenBoxExpiries.clear();
    logs.clear();
    matches.clear();
    orders.clear();
    dailyMissions = MockData.dailyMissions();
    weeklyMissions = MockData.weeklyMissions();
    _dailyClearCounted = false;
    _lastPlayedDayStart = null;
    _didInitialInventorySync = false;
  }

  bool _sameDateTimeList(List<DateTime> a, List<DateTime> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].millisecondsSinceEpoch != b[i].millisecondsSinceEpoch) {
        return false;
      }
    }
    return true;
  }

  void _restoreExpiriesList(
    List<DateTime> target,
    dynamic serverRaw,
    List<String> localRaw,
    int serverCount,
  ) {
    target.clear();
    final now = _now();
    final cutoff = now.subtract(_openGrace);
    var rawTotal = 0;

    if (serverRaw is List) {
      for (final item in serverRaw) {
        final dt = DateTime.tryParse(item.toString());
        if (dt != null) {
          rawTotal++;
          if (dt.isAfter(cutoff)) {
            target.add(dt);
          }
        }
      }
      // 서버가 만료 시각 배열에 기록하지 않고 currentBoxes만 추가한 경우(레거시/워커 지급)만 부족분 보충
      // 이미 만료된 항목을 이중 차감하지 않도록 rawTotal 기준으로만 차액을 계산
      if (serverCount > rawTotal) {
        final diff = serverCount - rawTotal;
        for (var i = 0; i < diff; i++) {
          target.add(now.add(Economy.boxLifetime));
        }
      } else if (target.length > serverCount) {
        target.sort();
        while (target.length > serverCount) {
          target.removeAt(0);
        }
      }
    } else {
      for (final s in localRaw) {
        final dt = DateTime.tryParse(s);
        if (dt != null && dt.isAfter(cutoff)) {
          target.add(dt);
        }
      }
      if (target.length < serverCount) {
        final diff = serverCount - target.length;
        for (var i = 0; i < diff; i++) {
          target.add(now.add(Economy.boxLifetime));
        }
      } else if (target.length > serverCount) {
        target.sort();
        while (target.length > serverCount) {
          target.removeAt(0);
        }
      }
    }
    target.sort();
  }

  /// Firestore `daily_missions` / `weekly_missions` 서브컬렉션에서 미션 진행도·수령 여부 복원
  Future<void> _fetchServerMissions(String uid) async {
    if (_isResettingProgress) return;
    final startGen = _resetGeneration;
    try {
      final dailyKey = _cycleKey(_dailyStart);
      final weeklyKey = _cycleKey(_weeklyStart);
      final userRef = FirebaseFirestore.instance.collection('users').doc(uid);

      final results = await Future.wait([
        userRef.collection('daily_missions').doc(dailyKey).get(),
        userRef.collection('weekly_missions').doc(weeklyKey).get(),
      ]).timeout(const Duration(seconds: 4));

      if (_isResettingProgress || startGen != _resetGeneration) return;

      final dSnap = results[0];
      final wSnap = results[1];

      if (dSnap.exists) {
        final dMap = dSnap.data()?['missions'] as Map<String, dynamic>?;
        _applyMissionMap(dailyMissions, dMap);
      }
      if (wSnap.exists) {
        final wMap = wSnap.data()?['missions'] as Map<String, dynamic>?;
        _applyMissionMap(weeklyMissions, wMap);
      }
      _checkDailyClear();
      await _persistSession();
      notifyListeners();
    } catch (e) {
      debugPrint('[AppState] _fetchServerMissions notice: $e');
    }
  }

  bool isSyncingMatches = false;
  DateTime? lastMatchSyncAt;
  String? matchSyncNotice;
  bool? lastSyncPlayerFound;

  /// 서버 `pubgStats` 객체(공식 경쟁전 티어·RP·전적 요약)를 `myStats`에 반영
  void _applyServerPubgStats(Map<String, dynamic>? statsMap) {
    final nick = pubgNickname;
    if (statsMap == null || nick == null || nick.isEmpty) return;
    final serverTier = statsMap['tier'] as String?;
    final hasTierField = serverTier != null && serverTier.trim().isNotEmpty;
    final prev = myStats;
    myStats = PlayerStats(
      nickname: (statsMap['nickname'] as String?) ?? nick,
      tier: hasTierField ? serverTier.trim() : (prev?.tier ?? '언랭크'),
      kda: (statsMap['kda'] as num?)?.toDouble() ?? prev?.kda ?? 0.0,
      avgDamage: (statsMap['avgDamage'] as num?)?.toInt() ?? prev?.avgDamage ?? 0,
      avgRank: (statsMap['avgRank'] as num?)?.toDouble() ?? prev?.avgRank ?? 0.0,
      mainRole: prev?.mainRole ?? '올라운더',
      top10Rate: (statsMap['top10Rate'] as num?)?.toDouble() ?? prev?.top10Rate ?? 0.0,
      rankPoint: (statsMap['rankPoint'] as num?)?.toInt() ?? prev?.rankPoint,
      bestTier: (statsMap['bestTier'] as String?) ?? prev?.bestTier,
      rankedMode: (statsMap['rankedMode'] as String?) ?? prev?.rankedMode,
      isOfficialTier: hasTierField || (prev?.isOfficialTier ?? false),
    );
  }

  /// 실제 매치 기록을 기반으로 내 OP.GG / DAK.GG 요약 스탯(`myStats`) 재산출 (공식 티어는 유지)
  void _recomputeMyStatsFromMatches() {
    final nick = pubgNickname;
    if (nick == null || nick.isEmpty) return;
    final prev = myStats;
    if (matches.isEmpty) {
      if (prev == null) {
        myStats = boxRewardService.isMock
            ? MockData.playerFor(nick, _rng)
            : PlayerStats(
                nickname: nick,
                tier: '언랭크',
                kda: 0.0,
                avgDamage: 0,
                avgRank: 0.0,
              );
      }
      return;
    }

    final total = matches.length;
    var kills = 0;
    var assists = 0;
    var dmg = 0;
    var rankSum = 0;
    var wins = 0;
    var top10s = 0;

    for (final m in matches) {
      kills += m.kills;
      assists += m.assists;
      dmg += m.damage;
      rankSum += m.rank;
      if (m.rank == 1) wins++;
      if (m.rank <= 10) top10s++;
    }

    final deaths = max(1, total - wins);
    final kda = (kills + assists) / deaths;
    final avgDmg = (dmg / total).round();
    final avgRank = rankSum / total;
    final top10Rate = (top10s / total) * 100.0;

    final resolvedTier = (prev != null && prev.isOfficialTier)
        ? prev.tier
        : (boxRewardService.isMock ? (prev?.tier ?? '골드 1') : '언랭크');

    myStats = PlayerStats(
      nickname: nick,
      tier: resolvedTier,
      kda: double.parse(kda.toStringAsFixed(2)),
      avgDamage: avgDmg,
      avgRank: double.parse(avgRank.toStringAsFixed(1)),
      mainRole: prev?.mainRole ?? '올라운더',
      top10Rate: double.parse(top10Rate.toStringAsFixed(1)),
      rankPoint: prev?.rankPoint,
      bestTier: prev?.bestTier,
      rankedMode: prev?.rankedMode,
      isOfficialTier: prev?.isOfficialTier ?? false,
    );
  }

  bool _isMatchForCurrentNickname(MatchRecord r) {
    final cur = pubgNickname?.trim().toLowerCase();
    final n = r.pubgName?.trim().toLowerCase();
    if (cur == null || cur.isEmpty || n == null || n.isEmpty) return true;
    return n == cur;
  }

  /// Firestore `users/{uid}/matches` 서브컬렉션에서 최근 매치 기록 복원
  Future<void> _fetchServerMatches(String uid) async {
    try {
      final snap = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('matches')
          .orderBy('playedAt', descending: true)
          .limit(30)
          .get()
          .timeout(const Duration(seconds: 4));

      if (snap.docs.isNotEmpty) {
        var added = false;
        for (final doc in snap.docs) {
          final d = doc.data();
          final record = MatchRecord.fromMap(d, docId: doc.id);
          if (!_isMatchForCurrentNickname(record)) continue;
          final idx = matches.indexWhere((m) => m.id == record.id);
          if (idx >= 0) {
            matches[idx] = record;
          } else {
            matches.add(record);
          }
          added = true;
        }
        if (added) {
          matches.sort((a, b) => b.playedAt.compareTo(a.playedAt));
          _recomputeMyStatsFromMatches();
          notifyListeners();
        }
      }
    } catch (e) {
      debugPrint('[AppState] _fetchServerMatches notice: $e');
    }
  }

  /// 서버 `users/{uid}` 문서 및 서브컬렉션 데이터를 앱 상태에 통합 복원
  Future<void> _restoreFromServerData(
    String uid,
    Map<String, dynamic> data,
    SharedPreferences prefs, {
    bool isExplicitLogin = false,
  }) async {
    final prevUid = prefs.getString(_prefFirebaseUid);
    final isSameUid = prevUid == null || prevUid == uid;

    phoneVerified = true;
    username = data['username'] as String? ?? username;
    userName = data['userName'] as String? ?? data['username'] as String? ?? '플레이어';
    phone = data['phone'] as String? ?? data['phoneNumber'] as String? ?? '';

    final shard = data['pubgPlatform'] as String? ?? 'steam';
    pubgPlatform = shard == 'kakao' ? PubgPlatform.kakao : PubgPlatform.steam;

    pubgNickname = data['pubgName'] as String?;
    ownershipVerified = data['ownershipVerified'] as bool? ?? false;
    userRole = (data['role'] as String?)?.trim() ?? 'user';
    playtimeCrossChecked = ownershipVerified;
    firstMatchCrossChecked = ownershipVerified;

    if (pubgPlatform == PubgPlatform.steam) {
      steamId = data['steamId'] as String? ?? data['steamId64'] as String?;
      steamName = data['steamPersonaName'] as String? ?? steamId;
      steamAvatarUrl = data['steamAvatarUrl'] as String?;
      if (steamId != null && steamAvatarUrl != null) {
        steamProfile = SteamProfile(
          steamId: steamId!,
          personaName: steamName ?? '',
          avatarUrl: steamAvatarUrl!,
          profileUrl: 'https://steamcommunity.com/profiles/$steamId',
          isPublic: true,
        );
      }
    } else {
      kakaoId = data['kakaoId'] as String?;
      kakaoName = data['kakaoNickname'] as String? ?? kakaoId;
    }

    // 포인트 복원 (명시적 로그인 시 타 계정 로컬 잔액 혼입 방지)
    final serverPoints = (data['currentPoints'] as num?)?.toInt() ?? 0;
    final localSavedPoints = isSameUid ? (prefs.getInt(_prefPoints) ?? 0) : 0;
    if (isExplicitLogin && !isSameUid) {
      points = serverPoints;
    } else {
      points = max(serverPoints, max(points, localSavedPoints));
      if (points > serverPoints && !isExplicitLogin) {
        unawaited(boxRewardService.syncDemoActionOnServer(
            'add_points', {'amount': points - serverPoints}));
      }
    }

    // 일반상자 / 황금상자 및 개별 만료 시각 복원
    final serverBoxes = (data['currentBoxes'] as num?)?.toInt() ?? 0;
    final serverGolden = (data['currentGoldenBoxes'] as num?)?.toInt() ?? 0;
    final savedNormal = isSameUid ? (prefs.getStringList(_prefNormalBoxExpiries) ?? []) : <String>[];
    final savedGolden = isSameUid ? (prefs.getStringList(_prefGoldenBoxExpiries) ?? []) : <String>[];

    _restoreExpiriesList(_normalBoxExpiries, data['normalBoxExpiries'], savedNormal, serverBoxes);
    _restoreExpiriesList(_goldenBoxExpiries, data['goldenBoxExpiries'], savedGolden, serverGolden);
    // 복원 시 이미 만료된 상자가 걸러졌다면 서버 Firestore 잔액·배열도 함께 정리
    if (_normalBoxExpiries.length < serverBoxes ||
        _goldenBoxExpiries.length < serverGolden) {
      _syncPurgedInventoryToServer();
    }

    // 출석, 룰렛 티켓, 통계 복원
    attendanceStreak = (data['attendanceStreak'] as num?)?.toInt() ?? 1;
    rouletteTickets = (data['rouletteTickets'] as num?)?.toInt() ??
        (isSameUid ? (prefs.getInt(_prefRouletteTickets) ?? 0) : 0);
    todayBoxesEarned = (data['todayBoxesEarned'] as num?)?.toInt() ??
        (isSameUid ? (prefs.getInt(_prefTodayBoxes) ?? 0) : 0);
    openedCount = (data['openedCount'] as num?)?.toInt() ?? 0;
    final attIso = data['lastAttendanceIso'] as String?;
    if (attIso != null) {
      lastAttendance = DateTime.tryParse(attIso);
    } else if (isSameUid) {
      final attMs = prefs.getInt(_prefLastAttendance);
      if (attMs != null) lastAttendance = DateTime.fromMillisecondsSinceEpoch(attMs);
    }

    final curDailyKey = _cycleKey(_dailyStart);
    final serverAdCycle = data['dailyAdRouletteCycleKey'] as String?;
    if (serverAdCycle == curDailyKey) {
      dailyAdRouletteCycleKey = serverAdCycle!;
      dailyAdRouletteUsed =
          (data['dailyAdRouletteUsed'] as num?)?.toInt() ?? 0;
    } else if (serverAdCycle != null && serverAdCycle.isNotEmpty) {
      dailyAdRouletteCycleKey = curDailyKey;
      dailyAdRouletteUsed = 0;
    } else if (isSameUid) {
      final savedAdCycle = prefs.getString(_prefDailyAdRouletteCycleKey) ?? '';
      if (savedAdCycle == curDailyKey) {
        dailyAdRouletteCycleKey = savedAdCycle;
        dailyAdRouletteUsed = prefs.getInt(_prefDailyAdRouletteUsed) ?? 0;
      } else {
        dailyAdRouletteCycleKey = curDailyKey;
        dailyAdRouletteUsed = 0;
      }
    } else {
      dailyAdRouletteCycleKey = curDailyKey;
      dailyAdRouletteUsed = 0;
    }

    // 오늘 누적 플레이시간 · 수령 스텝 · 광고 시간 한도 확장(+25분) 주기 복원
    final serverPlayCycle = data['todayPlayCycleKey'] as String?;
    if (serverPlayCycle == curDailyKey) {
      todayPlayCycleKey = curDailyKey;
      todayPlayMinutes = (data['todayPlayMinutes'] as num?)?.toInt() ?? 0;
      claimedPlaySteps.clear();
      final rawSteps = data['claimedPlaySteps'];
      if (rawSteps is List) {
        for (final item in rawSteps) {
          final step = (item as num?)?.toInt();
          if (step != null && step > 0) claimedPlaySteps.add(step);
        }
      }
    } else if (serverPlayCycle != null && serverPlayCycle.isNotEmpty) {
      todayPlayCycleKey = curDailyKey;
      todayPlayMinutes = 0;
      claimedPlaySteps.clear();
    } else if (isSameUid) {
      final savedPlayCycle = prefs.getString(_prefTodayPlayCycleKey) ?? '';
      if (savedPlayCycle == curDailyKey) {
        todayPlayCycleKey = savedPlayCycle;
        todayPlayMinutes = prefs.getInt(_prefTodayPlayMinutes) ?? 0;
        claimedPlaySteps.clear();
        for (final s in prefs.getStringList(_prefClaimedPlaySteps) ?? const []) {
          final step = int.tryParse(s);
          if (step != null && step > 0) claimedPlaySteps.add(step);
        }
      } else {
        todayPlayCycleKey = curDailyKey;
        todayPlayMinutes = 0;
        claimedPlaySteps.clear();
      }
    } else {
      todayPlayCycleKey = curDailyKey;
      todayPlayMinutes = 0;
      claimedPlaySteps.clear();
    }

    final serverExtraPlayCycle =
        data['dailyExtraPlayMinutesCycleKey'] as String?;
    final serverLegacyExtraCapCycle =
        data['dailyExtraBoxCapCycleKey'] as String?;
    if (serverExtraPlayCycle == curDailyKey) {
      dailyExtraPlayMinutesCycleKey = curDailyKey;
      dailyExtraPlayMinutes =
          (data['dailyExtraPlayMinutes'] as num?)?.toInt() ?? 0;
    } else if (serverLegacyExtraCapCycle == curDailyKey &&
        ((data['dailyExtraBoxCap'] as num?)?.toInt() ?? 0) > 0) {
      dailyExtraPlayMinutesCycleKey = curDailyKey;
      dailyExtraPlayMinutes = Economy.dailyExtraPlayMinutesBonus;
    } else if (serverExtraPlayCycle != null && serverExtraPlayCycle.isNotEmpty) {
      dailyExtraPlayMinutesCycleKey = curDailyKey;
      dailyExtraPlayMinutes = 0;
    } else if (isSameUid) {
      final savedExtraPlayCycle =
          prefs.getString(_prefDailyExtraPlayMinutesCycleKey) ?? '';
      if (savedExtraPlayCycle == curDailyKey) {
        dailyExtraPlayMinutesCycleKey = savedExtraPlayCycle;
        dailyExtraPlayMinutes =
            prefs.getInt(_prefDailyExtraPlayMinutes) ?? 0;
      } else {
        dailyExtraPlayMinutesCycleKey = curDailyKey;
        dailyExtraPlayMinutes = 0;
      }
    } else {
      dailyExtraPlayMinutesCycleKey = curDailyKey;
      dailyExtraPlayMinutes = 0;
    }

    // 일일 배그 OX 퀴즈 주기 복원
    final serverQuizCycle = data['dailyQuizCycleKey'] as String?;
    if (serverQuizCycle == curDailyKey) {
      dailyQuizCycleKey = curDailyKey;
      dailyQuizPlayed = (data['dailyQuizPlayed'] as num?)?.toInt() ?? 0;
      dailyQuizAdUnlocked = (data['dailyQuizAdUnlocked'] as num?)?.toInt() ?? 0;
    } else if (serverQuizCycle != null && serverQuizCycle.isNotEmpty) {
      dailyQuizCycleKey = curDailyKey;
      dailyQuizPlayed = 0;
      dailyQuizAdUnlocked = 0;
    } else if (isSameUid) {
      final savedQuizCycle = prefs.getString(_prefDailyQuizCycleKey) ?? '';
      if (savedQuizCycle == curDailyKey) {
        dailyQuizCycleKey = savedQuizCycle;
        dailyQuizPlayed = prefs.getInt(_prefDailyQuizPlayed) ?? 0;
        dailyQuizAdUnlocked = prefs.getInt(_prefDailyQuizAdUnlocked) ?? 0;
      } else {
        dailyQuizCycleKey = curDailyKey;
        dailyQuizPlayed = 0;
        dailyQuizAdUnlocked = 0;
      }
    } else {
      dailyQuizCycleKey = curDailyKey;
      dailyQuizPlayed = 0;
      dailyQuizAdUnlocked = 0;
    }
    if (isSameUid) {
      recentQuizIds
        ..clear()
        ..addAll(prefs.getStringList(_prefRecentQuizIds) ?? const []);
      final savedPopupMs = prefs.getInt(_prefLastPopupAdAt);
      lastPopupAdShownAt = savedPopupMs != null
          ? DateTime.fromMillisecondsSinceEpoch(savedPopupMs)
          : null;
      claimsSinceLastPopupAd = prefs.getInt(_prefClaimsSincePopupAd) ?? 0;
    }

    // 로컬 미션 캐시 먼저 반영 (동일 주기/동일 계정인 경우)
    if (isSameUid) {
      _restoreMissionsFromPrefs(prefs);
    }

    // 로컬 적립 로그 복원
    if (isSameUid) {
      final logStrings = prefs.getStringList(_prefLogs) ?? [];
      if (logStrings.isNotEmpty && logs.isEmpty) {
        for (final s in logStrings) {
          try {
            final m = jsonDecode(s) as Map<String, dynamic>;
            logs.add(RewardLog.fromJson(m));
          } catch (_) {}
        }
      }
    }

    if (pubgNickname != null) {
      final rawPubgStats = data['pubgStats'];
      if (rawPubgStats is Map) {
        _applyServerPubgStats(Map<String, dynamic>.from(rawPubgStats));
      } else if (isSameUid && prefs.getString(_prefPubgTier) != null) {
        myStats = PlayerStats(
          nickname: pubgNickname!,
          tier: prefs.getString(_prefPubgTier)!,
          kda: 0.0,
          avgDamage: 0,
          avgRank: 0.0,
          rankPoint: prefs.getInt(_prefPubgRp),
          bestTier: prefs.getString(_prefPubgBestTier),
          rankedMode: prefs.getString(_prefPubgRankedMode),
          isOfficialTier: true,
        );
      } else {
        myStats = boxRewardService.isMock
            ? MockData.playerFor(pubgNickname!, _rng)
            : PlayerStats(
                nickname: pubgNickname!,
                tier: '언랭크',
                kda: 0.0,
                avgDamage: 0,
                avgRank: 0.0,
              );
      }
    }

    // 서버 미션 진행도 / 원장 / 매치 기록 즉시 조회
    await Future.wait([
      _fetchServerMissions(uid),
      _fetchServerLedgerLogs(uid),
      _fetchServerMatches(uid),
    ]);

    _listenToUserDoc();
    await _persistSession();
    notifyListeners();

    // 저장된 매치가 없거나 공식 경쟁전 티어·팀원 목록 메타데이터가 아직 없으면 실제 PUBG API 전적 자동 조회
    final needsPubgRefresh = matches.isEmpty ||
        myStats?.isOfficialTier != true ||
        matches.any((m) => m.id.length == 36 && !m.hasTeammateMeta);
    if (needsPubgRefresh && pubgNickname != null && !boxRewardService.isMock) {
      unawaited(refreshPubgMatches(isInitialLink: false));
    }
  }

  void _restoreMissionsFromPrefs(SharedPreferences prefs) {
    final curDailyKey = _cycleKey(_dailyStart);
    final savedDailyKey = prefs.getString(_prefDailyCycleKey);
    if (savedDailyKey == curDailyKey) {
      final raw = prefs.getString(_prefDailyMissions);
      if (raw != null) {
        try {
          _applyMissionMap(dailyMissions, jsonDecode(raw) as Map<String, dynamic>);
        } catch (_) {}
      }
    }

    final curWeeklyKey = _cycleKey(_weeklyStart);
    final savedWeeklyKey = prefs.getString(_prefWeeklyCycleKey);
    if (savedWeeklyKey == curWeeklyKey) {
      final raw = prefs.getString(_prefWeeklyMissions);
      if (raw != null) {
        try {
          _applyMissionMap(weeklyMissions, jsonDecode(raw) as Map<String, dynamic>);
        } catch (_) {}
      }
    }
    _checkDailyClear();
  }

  /// 앱 구동 시 로컬 스토리지에서 세션 복원 및 Firestore 실시간 동기화 연결
  Future<void> initSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      isDarkMode = prefs.getBool(_prefDarkMode) ?? false;
      AppColors.setDarkMode(isDarkMode);
      pushEnabled = prefs.getBool(_prefPushEnabled) ?? true;
      alarmPopupEnabled = prefs.getBool(_prefAlarmPopupEnabled) ?? true;
      alarmVibrationEnabled = prefs.getBool(_prefAlarmVibrationEnabled) ?? true;

      var hasFirebaseApp = false;
      try {
        hasFirebaseApp = Firebase.apps.isNotEmpty;
      } catch (_) {}

      final autoLogin = prefs.getBool(prefAutoLogin) ?? true;
      if (hasFirebaseApp && !boxRewardService.isMock && !autoLogin) {
        notifyListeners();
        return;
      }

      // 1. Firebase Auth 로그인 세션 우선 확인 (모바일 앱 재실행 또는 기기 변경 대응)
      var currentUid = authRepository.firebaseUid;
      if (currentUid == null &&
          hasFirebaseApp &&
          !boxRewardService.isMock &&
          autoLogin) {
        final savedId = prefs.getString(prefSavedLoginId);
        final savedPw = prefs.getString(_prefAutoLoginPassword);
        if (savedId != null &&
            savedId.isNotEmpty &&
            savedPw != null &&
            savedPw.isNotEmpty) {
          try {
            await signInWithIdPassword(username: savedId, password: savedPw);
            currentUid = authRepository.firebaseUid;
          } catch (e) {
            debugPrint('[AppState] Auto re-login notice: $e');
          }
        }
      }
      if (currentUid != null) {
        try {
          final doc = await FirebaseFirestore.instance
              .collection('users')
              .doc(currentUid)
              .get()
              .timeout(const Duration(seconds: 4));

          if (doc.exists) {
            await _restoreFromServerData(
              currentUid,
              doc.data() ?? {},
              prefs,
              isExplicitLogin: false,
            );
            return;
          }
        } catch (serverErr) {
          debugPrint('[AppState] Server user doc fetch notice: $serverErr');
        }
      }

      // 2. 오프라인/지연 시 로컬 SharedPreferences 세션 복원
      // 단, 실제 앱(Firebase.apps.isNotEmpty && !isMock)에서 FirebaseAuth 세션이 비어 있으면(null)
      // 서버 동기화가 불가능하므로 로컬 세션만으로 홈 화면에 진입하지 않고 로그인(온보딩) 화면을 표시합니다.
      if (hasFirebaseApp && !boxRewardService.isMock && currentUid == null) {
        notifyListeners();
        return;
      }

      final savedPlatform = PubgPlatform.fromShard(prefs.getString(_prefPubgPlatform));
      final savedSteamId = prefs.getString(_prefSteamId);
      final savedKakaoId = prefs.getString(_prefKakaoId);
      final savedPubgNick = prefs.getString(_prefPubgNickname);

      final hasLinkedAccount = savedPlatform == PubgPlatform.kakao
          ? savedKakaoId != null
          : savedSteamId != null;

      if (hasLinkedAccount && savedPubgNick != null) {
        phoneVerified = prefs.getBool(_prefPhoneVerified) ?? true;
        userName = prefs.getString(_prefUserName) ?? '플레이어';
        phone = prefs.getString(_prefPhone) ?? '';
        username = prefs.getString(_prefUsername);
        pubgPlatform = savedPlatform;
        steamId = savedSteamId;
        steamName = prefs.getString(_prefSteamName) ?? 'Steam User';
        steamAvatarUrl = prefs.getString(_prefSteamAvatar);
        if (steamId != null && steamAvatarUrl != null) {
          steamProfile = SteamProfile(
            steamId: steamId!,
            personaName: steamName ?? '',
            avatarUrl: steamAvatarUrl!,
            profileUrl: 'https://steamcommunity.com/profiles/$steamId',
            isPublic: true,
          );
        }
        kakaoId = savedKakaoId;
        kakaoName = prefs.getString(_prefKakaoName);
        pubgNickname = savedPubgNick;
        ownershipVerified = prefs.getBool(_prefOwnershipVerified) ?? false;
        userRole = prefs.getString(_prefUserRole) ?? 'user';
        playtimeCrossChecked = ownershipVerified;
        firstMatchCrossChecked = ownershipVerified;

        final startedAtMs = prefs.getInt(_prefCasualVerifyingStartedAt);
        if (startedAtMs != null) {
          casualVerificationStartedAt =
              DateTime.fromMillisecondsSinceEpoch(startedAtMs);
        }

        points = prefs.getInt(_prefPoints) ?? 0;
        todayBoxesEarned = prefs.getInt(_prefTodayBoxes) ?? 0;
        todayMissionBoxesEarned = prefs.getInt(_prefTodayMissionBoxes) ?? 0;
        attendanceStreak = prefs.getInt(_prefAttendanceStreak) ?? 1;
        rouletteTickets = prefs.getInt(_prefRouletteTickets) ?? 0;
        final curDailyKey = _cycleKey(_dailyStart);
        final savedAdCycle = prefs.getString(_prefDailyAdRouletteCycleKey) ?? '';
        if (savedAdCycle == curDailyKey) {
          dailyAdRouletteCycleKey = savedAdCycle;
          dailyAdRouletteUsed = prefs.getInt(_prefDailyAdRouletteUsed) ?? 0;
        } else {
          dailyAdRouletteCycleKey = curDailyKey;
          dailyAdRouletteUsed = 0;
        }
        final savedPlayCycle = prefs.getString(_prefTodayPlayCycleKey) ?? '';
        if (savedPlayCycle == curDailyKey) {
          todayPlayCycleKey = savedPlayCycle;
          todayPlayMinutes = prefs.getInt(_prefTodayPlayMinutes) ?? 0;
          claimedPlaySteps.clear();
          for (final s in prefs.getStringList(_prefClaimedPlaySteps) ?? const []) {
            final step = int.tryParse(s);
            if (step != null && step > 0) claimedPlaySteps.add(step);
          }
        } else {
          todayPlayCycleKey = curDailyKey;
          todayPlayMinutes = 0;
          claimedPlaySteps.clear();
        }
        final savedExtraPlayCycle =
            prefs.getString(_prefDailyExtraPlayMinutesCycleKey) ?? '';
        if (savedExtraPlayCycle == curDailyKey) {
          dailyExtraPlayMinutesCycleKey = savedExtraPlayCycle;
          dailyExtraPlayMinutes =
              prefs.getInt(_prefDailyExtraPlayMinutes) ?? 0;
        } else {
          dailyExtraPlayMinutesCycleKey = curDailyKey;
          dailyExtraPlayMinutes = 0;
        }
        final savedQuizCycle = prefs.getString(_prefDailyQuizCycleKey) ?? '';
        if (savedQuizCycle == curDailyKey) {
          dailyQuizCycleKey = savedQuizCycle;
          dailyQuizPlayed = prefs.getInt(_prefDailyQuizPlayed) ?? 0;
          dailyQuizAdUnlocked = prefs.getInt(_prefDailyQuizAdUnlocked) ?? 0;
        } else {
          dailyQuizCycleKey = curDailyKey;
          dailyQuizPlayed = 0;
          dailyQuizAdUnlocked = 0;
        }
        recentQuizIds
          ..clear()
          ..addAll(prefs.getStringList(_prefRecentQuizIds) ?? const []);
        final savedPopupMs = prefs.getInt(_prefLastPopupAdAt);
        lastPopupAdShownAt = savedPopupMs != null
            ? DateTime.fromMillisecondsSinceEpoch(savedPopupMs)
            : null;
        claimsSinceLastPopupAd = prefs.getInt(_prefClaimsSincePopupAd) ?? 0;
        final attMs = prefs.getInt(_prefLastAttendance);
        if (attMs != null) {
          lastAttendance = DateTime.fromMillisecondsSinceEpoch(attMs);
        }

        final normalStrings = prefs.getStringList(_prefNormalBoxExpiries) ?? [];
        _normalBoxExpiries.clear();
        for (final s in normalStrings) {
          final dt = DateTime.tryParse(s);
          if (dt != null) _normalBoxExpiries.add(dt);
        }

        final goldenStrings = prefs.getStringList(_prefGoldenBoxExpiries) ?? [];
        _goldenBoxExpiries.clear();
        for (final s in goldenStrings) {
          final dt = DateTime.tryParse(s);
          if (dt != null) _goldenBoxExpiries.add(dt);
        }

        _purgeExpiredBoxes();
        _restoreMissionsFromPrefs(prefs);
        final logStrings = prefs.getStringList(_prefLogs) ?? [];
        if (logStrings.isNotEmpty && logs.isEmpty) {
          for (final s in logStrings) {
            try {
              final m = jsonDecode(s) as Map<String, dynamic>;
              logs.add(RewardLog.fromJson(m));
            } catch (_) {}
          }
        }
        final savedTier = prefs.getString(_prefPubgTier);
        if (savedTier != null && savedTier.isNotEmpty) {
          myStats = PlayerStats(
            nickname: pubgNickname!,
            tier: savedTier,
            kda: 0.0,
            avgDamage: 0,
            avgRank: 0.0,
            rankPoint: prefs.getInt(_prefPubgRp),
            bestTier: prefs.getString(_prefPubgBestTier),
            rankedMode: prefs.getString(_prefPubgRankedMode),
            isOfficialTier: true,
          );
        } else {
          myStats = boxRewardService.isMock
              ? MockData.playerFor(pubgNickname!, _rng)
              : PlayerStats(
                  nickname: pubgNickname!,
                  tier: '언랭크',
                  kda: 0.0,
                  avgDamage: 0,
                  avgRank: 0.0,
                );
        }

        // Firestore 실시간 리스너 연결 (서버 매치 감지 및 상자 동기화)
        _listenToUserDoc();

        // 서버 미션 진행도 / 원장 / 매치 기록 동기화 복원 (브라우저 재실행 시 최신 상태 보장)
        final effectiveUid = authRepository.firebaseUid ?? prefs.getString(_prefFirebaseUid);
        if (effectiveUid != null && effectiveUid.isNotEmpty) {
          unawaited(Future.wait([
            _fetchServerMissions(effectiveUid),
            _fetchServerLedgerLogs(effectiveUid),
            _fetchServerMatches(effectiveUid),
          ]).then((_) {
            final needsPubgRefresh = matches.isEmpty ||
                myStats?.isOfficialTier != true ||
                matches.any((m) => m.id.length == 36 && !m.hasTeammateMeta);
            if (needsPubgRefresh && pubgNickname != null && !boxRewardService.isMock) {
              unawaited(refreshPubgMatches(isInitialLink: false));
            }
          }));
        }

        // Firestore users/{uid} 문서 존재 보장 (서버 미션/상자 통신 404 원천 방지)
        authRepository.ensureUserDocExists(
          pubgPlatform: pubgPlatform.shard,
          pubgNickname: pubgNickname,
          steamId: steamId,
          steamName: steamName,
          steamAvatarUrl: steamAvatarUrl,
          kakaoId: kakaoId,
          kakaoName: kakaoName,
        );
      }
    } catch (e) {
      debugPrint('[AppState] initSession error: $e');
    }
    notifyListeners();
  }

  /// 상태 변경 시 로컬 스토리지에 영구 보존
  Future<void> _persistSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefDarkMode, isDarkMode);
      await prefs.setBool(_prefPushEnabled, pushEnabled);
      await prefs.setBool(_prefAlarmPopupEnabled, alarmPopupEnabled);
      await prefs.setBool(_prefAlarmVibrationEnabled, alarmVibrationEnabled);
      await prefs.setBool(_prefPhoneVerified, phoneVerified);
      if (userName != null) await prefs.setString(_prefUserName, userName!);
      if (phone != null) await prefs.setString(_prefPhone, phone!);
      await prefs.setString(_prefPubgPlatform, pubgPlatform.shard);
      if (steamId != null) await prefs.setString(_prefSteamId, steamId!);
      if (steamName != null) await prefs.setString(_prefSteamName, steamName!);
      if (steamAvatarUrl != null) {
        await prefs.setString(_prefSteamAvatar, steamAvatarUrl!);
      }
      if (kakaoId != null) await prefs.setString(_prefKakaoId, kakaoId!);
      if (kakaoName != null) await prefs.setString(_prefKakaoName, kakaoName!);
      if (pubgNickname != null) {
        await prefs.setString(_prefPubgNickname, pubgNickname!);
      }
      await prefs.setBool(_prefOwnershipVerified, ownershipVerified);
      await prefs.setString(_prefUserRole, userRole);

      if (casualVerificationStartedAt != null) {
        await prefs.setInt(_prefCasualVerifyingStartedAt,
            casualVerificationStartedAt!.millisecondsSinceEpoch);
      } else {
        await prefs.remove(_prefCasualVerifyingStartedAt);
      }

      await prefs.setInt(_prefPoints, points);
      await prefs.setInt(_prefTodayBoxes, todayBoxesEarned);
      await prefs.setInt(_prefTodayMissionBoxes, todayMissionBoxesEarned);
      await prefs.setInt(_prefAttendanceStreak, attendanceStreak);
      await prefs.setInt(_prefRouletteTickets, rouletteTickets);
      await prefs.setInt(_prefDailyAdRouletteUsed, effectiveDailyAdRouletteUsed);
      await prefs.setString(
        _prefDailyAdRouletteCycleKey,
        dailyAdRouletteCycleKey.isEmpty
            ? _cycleKey(_dailyStart)
            : dailyAdRouletteCycleKey,
      );
      await prefs.setInt(_prefTodayPlayMinutes, todayPlayMinutes);
      await prefs.setStringList(
        _prefClaimedPlaySteps,
        (claimedPlaySteps.toList()..sort()).map((e) => '$e').toList(),
      );
      await prefs.setString(
        _prefTodayPlayCycleKey,
        todayPlayCycleKey.isEmpty ? _cycleKey(_dailyStart) : todayPlayCycleKey,
      );
      await prefs.setInt(
          _prefDailyExtraPlayMinutes, effectiveDailyExtraPlayMinutes);
      await prefs.setString(
        _prefDailyExtraPlayMinutesCycleKey,
        dailyExtraPlayMinutesCycleKey.isEmpty
            ? _cycleKey(_dailyStart)
            : dailyExtraPlayMinutesCycleKey,
      );
      await prefs.setInt(_prefDailyQuizPlayed, effectiveDailyQuizPlayed);
      await prefs.setInt(
          _prefDailyQuizAdUnlocked, effectiveDailyQuizAdUnlocked);
      await prefs.setString(
        _prefDailyQuizCycleKey,
        dailyQuizCycleKey.isEmpty ? _cycleKey(_dailyStart) : dailyQuizCycleKey,
      );
      await prefs.setStringList(_prefRecentQuizIds, recentQuizIds);
      if (lastPopupAdShownAt != null) {
        await prefs.setInt(
            _prefLastPopupAdAt, lastPopupAdShownAt!.millisecondsSinceEpoch);
      } else {
        await prefs.remove(_prefLastPopupAdAt);
      }
      await prefs.setInt(_prefClaimsSincePopupAd, claimsSinceLastPopupAd);
      if (lastAttendance != null) {
        await prefs.setInt(
            _prefLastAttendance, lastAttendance!.millisecondsSinceEpoch);
      } else {
        await prefs.remove(_prefLastAttendance);
      }

      await prefs.setStringList(
        _prefNormalBoxExpiries,
        _normalBoxExpiries.map((e) => e.toIso8601String()).toList(),
      );
      await prefs.setStringList(
        _prefGoldenBoxExpiries,
        _goldenBoxExpiries.map((e) => e.toIso8601String()).toList(),
      );

      final uid = authRepository.firebaseUid;
      if (uid != null) {
        await prefs.setString(_prefFirebaseUid, uid);
      }
      if (username != null) {
        await prefs.setString(_prefUsername, username!);
      }
      if (logs.isNotEmpty) {
        await prefs.setStringList(
          _prefLogs,
          logs.take(50).map((e) => jsonEncode(e.toJson())).toList(),
        );
      }

      // 일일·주간 미션 진행도 및 수령 여부 영구 보존
      await prefs.setString(_prefDailyCycleKey, _cycleKey(_dailyStart));
      await prefs.setString(_prefDailyMissions, jsonEncode(_missionsToMap(dailyMissions)));
      await prefs.setString(_prefWeeklyCycleKey, _cycleKey(_weeklyStart));
      await prefs.setString(_prefWeeklyMissions, jsonEncode(_missionsToMap(weeklyMissions)));

      // PUBG 공식 티어 캐시 보존
      final st = myStats;
      if (st != null && st.isOfficialTier) {
        await prefs.setString(_prefPubgTier, st.tier);
        if (st.rankPoint != null) {
          await prefs.setInt(_prefPubgRp, st.rankPoint!);
        }
        if (st.bestTier != null) {
          await prefs.setString(_prefPubgBestTier, st.bestTier!);
        }
        if (st.rankedMode != null) {
          await prefs.setString(_prefPubgRankedMode, st.rankedMode!);
        }
      }
    } catch (e) {
      debugPrint('[AppState] _persistSession notice: $e');
    }
  }

  // ════════════════════════════════════════
  // 온보딩
  // ════════════════════════════════════════

  void verifyPhone({required String name, required String phoneNumber}) {
    userName = name;
    phone = phoneNumber;
    phoneVerified = true;
    _persistSession();
    notifyListeners();
  }

  /// 아이디 중복 확인 (사용 가능하면 true)
  Future<bool> checkUsernameAvailable(String username) async {
    return authRepository.checkUsernameAvailable(username);
  }

  /// 아이디/비밀번호 회원가입
  Future<bool> signUpWithIdPassword({
    required String username,
    required String password,
    required String phoneNumber,
    required String name,
  }) async {
    final success = await authRepository.signUpWithIdPassword(
      username: username,
      password: password,
      phoneNumber: phoneNumber,
      name: name,
    );
    if (success) {
      this.username = username;
      userName = name;
      phone = phoneNumber;
      phoneVerified = true;
      await _persistSession();
      _listenToUserDoc();
      notifyListeners();
      return true;
    }
    return false;
  }

  /// 아이디/비밀번호 로그인
  Future<bool> signInWithIdPassword({
    required String username,
    required String password,
  }) async {
    final data = await authRepository.signInWithIdPassword(
      username: username,
      password: password,
    );
    if (data != null) {
      _resetAccountDataOnly();
      this.username = username;
      final prefs = await SharedPreferences.getInstance();
      final uid = authRepository.firebaseUid ?? (data['uid'] as String? ?? '');
      await _restoreFromServerData(
        uid,
        data,
        prefs,
        isExplicitLogin: true,
      );
      return true;
    }
    return false;
  }

  /// 전화번호로 아이디 찾기
  Future<String?> findUsernameByPhone(String phoneNumber) async {
    return authRepository.findUsernameByPhone(phoneNumber);
  }

  /// 전화번호 인증 후 비밀번호 재설정
  Future<bool> resetPasswordByPhone({
    required String username,
    required String phoneNumber,
    required String newPassword,
  }) async {
    return authRepository.resetPasswordByPhone(
      username: username,
      phoneNumber: phoneNumber,
      newPassword: newPassword,
    );
  }

  /// P1-04: 휴대폰 SMS 인증번호 발송 요청
  Future<void> sendSmsVerification(String phoneNumber) async {
    await authRepository.sendVerificationCode(phoneNumber);
  }

  /// P1-04: 휴대폰 SMS 인증번호 검증 및 가입 완료
  Future<bool> verifyPhoneWithCode({
    required String name,
    required String phoneNumber,
    required String smsCode,
  }) async {
    final success = await authRepository.verifyPhoneCode(
      name: name,
      phoneNumber: phoneNumber,
      smsCode: smsCode,
    );
    if (success) {
      userName = name;
      phone = phoneNumber;
      phoneVerified = true;
      await _persistSession();
      notifyListeners();
      return true;
    }
    return false;
  }

  /// SMS 인증 서버 예외 또는 테스트 환경을 위한 fallback 본인인증
  Future<void> fallbackPhoneVerified({
    required String name,
    required String phoneNumber,
  }) async {
    userName = name;
    phone = phoneNumber;
    phoneVerified = true;
    await _persistSession();
    notifyListeners();
  }

  /// Steam OpenID 연동
  Future<void> linkSteam({SteamProfile? profile}) async {
    pubgPlatform = PubgPlatform.steam;
    kakaoId = null;
    kakaoName = null;
    if (profile != null) {
      steamId = profile.steamId;
      steamName = profile.personaName;
      steamAvatarUrl = profile.avatarUrl;
      steamProfile = profile;
    } else {
      await Future<void>.delayed(const Duration(milliseconds: 600));
      steamId = '7656119${1000000000 + _rng.nextInt(899999999)}';
      steamName = 'steam_user_${_rng.nextInt(9000) + 1000}';
    }

    try {
      await authRepository.linkSteamAccount(profile: profile);
    } catch (_) {}

    await _persistSession();
    notifyListeners();
  }

  /// 카카오 배틀그라운드 계정 연동
  Future<void> linkKakaoAccount({String? nickname}) async {
    pubgPlatform = PubgPlatform.kakao;
    steamId = null;
    steamName = null;
    steamAvatarUrl = null;
    steamProfile = null;
    kakaoId = 'kakao_${100000 + _rng.nextInt(899999)}';
    kakaoName = (nickname != null && nickname.trim().isNotEmpty)
        ? nickname.trim()
        : (userName?.isNotEmpty == true ? userName! : '카카오 플레이어');

    try {
      kakaoId = await authRepository.linkKakaoAccount(
        kakaoId: kakaoId,
        kakaoNickname: kakaoName,
      );
    } catch (_) {}

    await _persistSession();
    notifyListeners();
  }

  /// 플랫폼 다시 선택 (온보딩 3단계 → 2단계 복귀용)
  void resetPlatformSelection() {
    steamId = null;
    steamName = null;
    steamAvatarUrl = null;
    steamProfile = null;
    kakaoId = null;
    kakaoName = null;
    notifyListeners();
  }

  /// PUBG 닉네임 연결 (1단계 온보딩 완료 -> 홈 화면 진입)
  /// 가입 완료 즉시 실제 PUBG API에서 이전 매치 전적을 자동 조회하며, 보상 지급은 가입 이후 매치부터 판정
  Future<bool> verifyPubgNickname(String nickname) async {
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    if (nickname.trim().length < 3) return false;
    pubgNickname = nickname.trim();
    ownershipVerified = false; // 캐주얼 모드 인증 전까지 미인증 상태
    playtimeCrossChecked = false;
    myStats = boxRewardService.isMock
        ? MockData.playerFor(pubgNickname!, _rng)
        : PlayerStats(
            nickname: pubgNickname!,
            tier: '티어 조회 중...',
            kda: 0.0,
            avgDamage: 0,
            avgRank: 0.0,
          );

    try {
      await authRepository.linkPubgAccount(
        steamId: steamId ?? '',
        pubgNickname: pubgNickname!,
        pubgPlatform: pubgPlatform.shard,
        kakaoId: kakaoId,
      );
      _listenToUserDoc(); // Firestore 실시간 동기화 시작 (서버 매치 감지 반영)
    } catch (_) {}

    await _persistSession();
    notifyListeners();

    // 가입 직후 실제 PUBG API에서 최근 매치 전적을 비동기 즉시 동기화 (OP.GG / DAK.GG 전적 조회)
    if (!boxRewardService.isMock) {
      unawaited(refreshPubgMatches(
        overrideNickname: pubgNickname,
        isInitialLink: true,
      ));
    }
    return true;
  }

  /// 매치 기록 탭에서 닉네임 변경 및 즉시 PUBG API 전적 조회
  Future<bool> updatePubgNicknameAndSync(
    String newNickname, {
    PubgPlatform? platform,
  }) async {
    final trimmed = newNickname.trim();
    if (trimmed.length < 3) return false;
    pubgNickname = trimmed;
    if (platform != null) {
      pubgPlatform = platform;
    }
    matches.clear();
    myStats = boxRewardService.isMock
        ? MockData.playerFor(pubgNickname!, _rng)
        : PlayerStats(
            nickname: pubgNickname!,
            tier: '티어 조회 중...',
            kda: 0.0,
            avgDamage: 0,
            avgRank: 0.0,
          );
    notifyListeners();

    try {
      await authRepository.linkPubgAccount(
        steamId: steamId ?? '',
        pubgNickname: pubgNickname!,
        pubgPlatform: pubgPlatform.shard,
        kakaoId: kakaoId,
      );
    } catch (_) {}

    await _persistSession();
    await refreshPubgMatches(
      overrideNickname: pubgNickname,
      isInitialLink: true,
    );
    return true;
  }

  /// 실제 PUBG 공식 API에서 최근 매치 기록을 조회·갱신하고 가입 이후 매치 보상을 판정
  Future<int> refreshPubgMatches({
    String? overrideNickname,
    bool isInitialLink = false,
  }) async {
    final targetNick = (overrideNickname ?? pubgNickname)?.trim();
    if (targetNick == null || targetNick.isEmpty) return 0;
    if (isSyncingMatches) return matches.length;

    isSyncingMatches = true;
    matchSyncNotice = null;
    notifyListeners();

    try {
      if (boxRewardService.isMock) {
        await Future<void>.delayed(const Duration(milliseconds: 300));
        lastMatchSyncAt = _now();
        isSyncingMatches = false;
        notifyListeners();
        return matches.length;
      }

      final res = await boxRewardService.syncPlayerMatchesOnServer(
        pubgName: targetNick,
        pubgPlatform: pubgPlatform.shard,
        isInitialLink: isInitialLink,
        limit: 12,
      );

      if (res != null && res['success'] == true) {
        final found = res['playerFound'] == true;
        lastSyncPlayerFound = found;
        lastMatchSyncAt = _now();

        if (!found) {
          matchSyncNotice = res['message'] as String? ??
              'PUBG 공식 서버에서 [$targetNick] 닉네임을 찾을 수 없습니다. (영어 대·소문자 확인)';
        } else {
          final canonical = res['pubgName'] as String?;
          if (canonical != null && canonical.isNotEmpty) {
            pubgNickname = canonical;
          }
          final resolvedShard = res['pubgPlatform'] as String?;
          if (resolvedShard != null) {
            pubgPlatform = PubgPlatform.fromShard(resolvedShard);
          }

          final rawStats = res['stats'];
          if (rawStats is Map) {
            _applyServerPubgStats(Map<String, dynamic>.from(rawStats));
          }

          final rawList = res['matches'];
          if (rawList is List) {
            for (final item in rawList) {
              if (item is Map) {
                final map = Map<String, dynamic>.from(item);
                final record = MatchRecord.fromMap(map);
                if (!_isMatchForCurrentNickname(record)) continue;
                final idx = matches.indexWhere((m) => m.id == record.id);
                if (idx >= 0) {
                  matches[idx] = record;
                } else {
                  matches.add(record);
                }
              }
            }
            matches.sort((a, b) => b.playedAt.compareTo(a.playedAt));
          }

          _recomputeMyStatsFromMatches();

          final newlyMinutes = (res['newlyAddedPlayMinutes'] as num?)?.toInt() ?? 0;
          final promoted = res['verifiedPromoted'] == true;
          if (newlyMinutes > 0) {
            matchSyncNotice =
                '신규 매치 플레이시간 +$newlyMinutes분이 반영되었습니다! 홈 게이지에서 보상을 받으세요.';
          } else if (promoted) {
            matchSyncNotice = '캐주얼 5분 생존이 확인되어 본인 인증이 완료되었습니다! (+30P)';
          } else if (matches.isEmpty) {
            matchSyncNotice = '최근 14일 이내에 플레이한 공식 매치 기록이 없습니다.';
          } else {
            matchSyncNotice = 'PUBG 공식 서버에서 최근 매치 ${matches.length}건을 불러왔습니다.';
          }

          final uid = authRepository.firebaseUid;
          if (uid != null && (newlyMinutes > 0 || promoted)) {
            unawaited(Future.wait([
              _fetchServerMissions(uid),
              _fetchServerLedgerLogs(uid),
            ]));
          }
          await _persistSession();
        }
      } else {
        matchSyncNotice = '전적 서버 응답이 지연되고 있습니다. 잠시 후 다시 시도해주세요.';
      }
    } catch (e) {
      debugPrint('[AppState] refreshPubgMatches error: $e');
      matchSyncNotice = '전적 조회 중 오류가 발생했습니다.';
    } finally {
      isSyncingMatches = false;
      notifyListeners();
    }
    return matches.length;
  }

  StreamSubscription<dynamic>? _userDocSub;
  StreamSubscription<dynamic>? _matchesSub;
  StreamSubscription<dynamic>? _ledgerSub;
  Future<void> _serverSyncQueue = Future.value();
  bool _didInitialInventorySync = false;
  int _pendingBoxOps = 0;
  bool get _hasPendingBoxOps => _pendingBoxOps > 0;
  bool _isClaimingPlaytime = false;
  bool _isResettingProgress = false;
  int _resetGeneration = 0;

  /// 데모 동기화 및 서버 개봉/미션 수령 요청 순서를 보장하기 위한 직렬 큐
  Future<T> _runSerializedServerCall<T>(Future<T> Function() fn) {
    final prev = _serverSyncQueue;
    final completer = Completer<void>();
    _serverSyncQueue = completer.future;
    return prev.catchError((_) {}).then((_) => fn()).whenComplete(() {
      if (!completer.isCompleted) completer.complete();
    });
  }

  /// Firestore `users/{uid}` 실시간 구독:
  /// 구글 클라우드 서버(5분 주기 워커)가 매치를 감지해 DB를 업데이트하면 앱에 즉시 자동 반영!
  void _listenToUserDoc() async {
    var uid = authRepository.firebaseUid;
    if (uid == null) {
      try {
        final prefs = await SharedPreferences.getInstance();
        uid = prefs.getString(_prefFirebaseUid);
      } catch (_) {}
    }
    if (uid == null) return;
    unawaited(FcmService.syncToken());
    try {
      _userDocSub?.cancel();
      _userDocSub = FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .snapshots()
          .listen((snap) {
        if (!snap.exists) return;
        final data = snap.data();
        if (data == null) return;

        final serverBoxes = data['currentBoxes'] as int? ?? 0;
        final serverGolden = data['currentGoldenBoxes'] as int? ?? 0;

        // 최초 1회: 이전 로컬 데모 세션에 상자가 남아있으나 서버 잔액이 0인 경우 보정
        if (!_didInitialInventorySync) {
          _didInitialInventorySync = true;
          if (normalBoxes > serverBoxes || goldenBoxes > serverGolden) {
            unawaited(_runSerializedServerCall(
              () => boxRewardService.syncDemoActionOnServer(
                'ensure_min_inventory',
                {
                  'minBoxes': normalBoxes,
                  'minGoldenBoxes': goldenBoxes,
                  ..._inventorySyncPayload(),
                },
              ),
            ));
          }
        }

        var changed = false;

        // 0. 서버에서 role(admin/user) 변경 시 실시간 반영
        final serverRole = (data['role'] as String?)?.trim() ?? 'user';
        if (serverRole != userRole) {
          userRole = serverRole;
          changed = true;
        }

        // 1. 서버에서 본인 인증(캐주얼 모드 5분 완료) 승격 시
        if (data['ownershipVerified'] == true && !ownershipVerified) {
          ownershipVerified = true;
          playtimeCrossChecked = true;
          firstMatchCrossChecked = true;
          casualVerificationStartedAt = null;
          changed = true;
        }

        // 2. 서버에서 시간 보상/미션/드롭 상자 지급 시 (개봉/수령/추가 서버 동기화 중 레이스 컨디션 방지)
        if (!_hasPendingBoxOps && !_isClaimingPlaytime) {
          final serverNormalExpiries = data['normalBoxExpiries'];
          if (serverNormalExpiries is List) {
            final prevCount = normalBoxes;
            final beforeList = List<DateTime>.from(_normalBoxExpiries);
            _restoreExpiriesList(_normalBoxExpiries, serverNormalExpiries, const [], serverBoxes);
            if (_normalBoxExpiries.length != prevCount ||
                !_sameDateTimeList(beforeList, _normalBoxExpiries)) {
              if (_normalBoxExpiries.length > prevCount) {
                todayBoxesEarned += (_normalBoxExpiries.length - prevCount);
              }
              changed = true;
            }
          } else if (serverBoxes > normalBoxes) {
            final added = serverBoxes - normalBoxes;
            _addBoxes(_normalBoxExpiries, added);
            todayBoxesEarned += added;
            changed = true;
          }

          final serverGoldenExpiries = data['goldenBoxExpiries'];
          if (serverGoldenExpiries is List) {
            final beforeGolden = List<DateTime>.from(_goldenBoxExpiries);
            _restoreExpiriesList(_goldenBoxExpiries, serverGoldenExpiries, const [], serverGolden);
            if (!_sameDateTimeList(beforeGolden, _goldenBoxExpiries)) {
              changed = true;
            }
          } else if (serverGolden > goldenBoxes) {
            final addedGolden = serverGolden - goldenBoxes;
            _addBoxes(_goldenBoxExpiries, addedGolden);
            changed = true;
          }
        }

        // 2-b. 서버에서 오늘 누적 플레이시간 · 수령 스텝 · 광고 시간 한도 확장(+25분) 동기화
        if (!_isClaimingPlaytime && !_isResettingProgress) {
          final curDailyKey = _cycleKey(_dailyStart);
          if (data['todayPlayCycleKey'] == curDailyKey) {
            if (todayPlayCycleKey != curDailyKey) {
              todayPlayCycleKey = curDailyKey;
              todayPlayMinutes = 0;
              claimedPlaySteps.clear();
              changed = true;
            }
            final serverPlayMin = (data['todayPlayMinutes'] as num?)?.toInt() ?? 0;
            if (serverPlayMin > todayPlayMinutes) {
              todayPlayMinutes = serverPlayMin;
              changed = true;
            }
            final rawSteps = data['claimedPlaySteps'];
            if (rawSteps is List) {
              for (final item in rawSteps) {
                final step = (item as num?)?.toInt();
                if (step != null && step > 0 && claimedPlaySteps.add(step)) {
                  changed = true;
                }
              }
            }
          }
          if (data['dailyExtraPlayMinutesCycleKey'] == curDailyKey) {
            final serverExtraMin =
                (data['dailyExtraPlayMinutes'] as num?)?.toInt() ?? 0;
            if (dailyExtraPlayMinutesCycleKey != curDailyKey ||
                serverExtraMin > dailyExtraPlayMinutes) {
              dailyExtraPlayMinutesCycleKey = curDailyKey;
              dailyExtraPlayMinutes = serverExtraMin;
              changed = true;
            }
          }
          if (data['dailyQuizCycleKey'] == curDailyKey) {
            final serverQuizPlayed =
                (data['dailyQuizPlayed'] as num?)?.toInt() ?? 0;
            final serverQuizAdUnlocked =
                (data['dailyQuizAdUnlocked'] as num?)?.toInt() ?? 0;
            if (dailyQuizCycleKey != curDailyKey) {
              dailyQuizCycleKey = curDailyKey;
              dailyQuizPlayed = serverQuizPlayed;
              dailyQuizAdUnlocked = serverQuizAdUnlocked;
              changed = true;
            } else {
              if (serverQuizPlayed > dailyQuizPlayed) {
                dailyQuizPlayed = serverQuizPlayed;
                changed = true;
              }
              if (serverQuizAdUnlocked > dailyQuizAdUnlocked) {
                dailyQuizAdUnlocked = serverQuizAdUnlocked;
                changed = true;
              }
            }
          }
        }

        // 3. 서버에서 포인트 업데이트 시
        final serverPoints = data['currentPoints'] as int? ?? 0;
        if (serverPoints > points) {
          points = serverPoints;
          changed = true;
        }

        // 4. 서버 pubgStats (공식 경쟁전 티어·RP) 업데이트 시
        final rawPubgStats = data['pubgStats'];
        if (rawPubgStats is Map) {
          final statsMap = Map<String, dynamic>.from(rawPubgStats);
          final serverTier = statsMap['tier'] as String?;
          if (serverTier != null &&
              serverTier.isNotEmpty &&
              (myStats?.tier != serverTier || myStats?.isOfficialTier != true)) {
            _applyServerPubgStats(statsMap);
            _recomputeMyStatsFromMatches();
            changed = true;
          }
        }

        if (changed) {
          _persistSession();
          notifyListeners();
        }
      }, onError: (_) {});

      // Firestore users/{uid}/matches 서브컬렉션 실시간 구독 (서버 워커 및 전적 갱신이 기록한 매치 실시간 반영)
      _matchesSub?.cancel();
      _matchesSub = FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('matches')
          .orderBy('playedAt', descending: true)
          .limit(30)
          .snapshots()
          .listen((snap) {
        var matchUpdated = false;
        for (final change in snap.docChanges) {
          if (change.type == DocumentChangeType.added ||
              change.type == DocumentChangeType.modified) {
            final d = change.doc.data();
            if (d == null) continue;
            final record = MatchRecord.fromMap(d, docId: change.doc.id);
            final idx = matches.indexWhere((m) => m.id == record.id);
            if (!_isMatchForCurrentNickname(record)) {
              if (idx >= 0) {
                matches.removeAt(idx);
                matchUpdated = true;
              }
              continue;
            }
            if (idx >= 0) {
              matches[idx] = record;
            } else {
              matches.add(record);
            }
            matchUpdated = true;
          }
        }
        if (matchUpdated) {
          matches.sort((a, b) => b.playedAt.compareTo(a.playedAt));
          _recomputeMyStatsFromMatches();
          notifyListeners();
        }
      }, onError: (_) {});

      // Firestore ledger 서브컬렉션 실시간 구독 (상자 개봉/미션 보상 즉시 반영)
      _ledgerSub?.cancel();
      _ledgerSub = FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('ledger')
          .orderBy('createdAt', descending: true)
          .limit(30)
          .snapshots()
          .listen((snap) {
        if (snap.docs.isEmpty) return;
        final serverLogs = <RewardLog>[];
        for (final d in snap.docs) {
          final data = d.data();
          final desc = data['description'] as String? ?? '포인트 적립';
          final pts = (data['amount'] as num?)?.toInt() ??
              (data['rewardBoxes'] as num?)?.toInt() ??
              0;
          final ts = data['createdAt'];
          final dt = ts is Timestamp ? ts.toDate() : DateTime.now();
          final type = data['type'] as String? ?? '';
          final src = type.contains('BOX')
              ? RewardSource.box
              : type.contains('MISSION')
                  ? RewardSource.attendance
                  : RewardSource.system;
          serverLogs.add(RewardLog(at: dt, title: desc, points: pts, source: src));
        }
        if (serverLogs.isNotEmpty) {
          logs.clear();
          logs.addAll(serverLogs);
          _persistSession();
          notifyListeners();
        }
      }, onError: (_) {});
    } catch (_) {}
  }

  /// 서버 원장(ledger) 서브컬렉션에서 최근 적립 내역 1회 조회
  Future<void> _fetchServerLedgerLogs(String uid) async {
    try {
      final snap = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('ledger')
          .orderBy('createdAt', descending: true)
          .limit(30)
          .get()
          .timeout(const Duration(seconds: 4));

      if (snap.docs.isNotEmpty) {
        final serverLogs = <RewardLog>[];
        for (final d in snap.docs) {
          final data = d.data();
          final desc = data['description'] as String? ?? '포인트 적립';
          final pts = (data['amount'] as num?)?.toInt() ??
              (data['rewardBoxes'] as num?)?.toInt() ??
              0;
          final ts = data['createdAt'];
          final dt = ts is Timestamp ? ts.toDate() : DateTime.now();
          final type = data['type'] as String? ?? '';
          final src = type.contains('BOX')
              ? RewardSource.box
              : type.contains('MISSION')
                  ? RewardSource.attendance
                  : RewardSource.system;
          serverLogs.add(RewardLog(at: dt, title: desc, points: pts, source: src));
        }
        if (serverLogs.isNotEmpty) {
          logs.clear();
          logs.addAll(serverLogs);
          await _persistSession();
          notifyListeners();
        }
      }
    } catch (_) {}
  }

  /// 캐주얼 모드 5분 본인 인증 시작 (30분 타임어택 가동)
  void startCasualVerification() {
    casualVerificationStartedAt = _now();
    final uid = authRepository.firebaseUid;
    if (uid != null) {
      try {
        FirebaseFirestore.instance.collection('users').doc(uid).update({
          'casualVerificationStartedAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        }).catchError((_) {});
      } catch (_) {}
    }
    _persistSession();
    notifyListeners();
  }

  /// 캐주얼 모드 인증 취소 / 재시도 초기화
  void cancelCasualVerification() {
    casualVerificationStartedAt = null;
    _persistSession();
    notifyListeners();
  }

  /// 캐주얼 모드 5분 생존 매치 감지 완료 -> 정식 인증 승격!
  /// 가입 축하 +30P는 클라이언트에서 1회 _log로 지급한다.
  /// 실 서버 경로(syncPubgMatchesWorker)도 Firestore에 +30P를 기록하지만,
  /// _listenToUserDoc()의 serverPoints > points 조건이 이미 더 높은 값일 때만 반영하므로
  /// 클라이언트 _log(1회) + 서버 동기화 중복 없이 안전하다.
  void completeCasualVerification() {
    if (ownershipVerified) return;
    ownershipVerified = true;
    playtimeCrossChecked = true;
    firstMatchCrossChecked = true;
    casualVerificationStartedAt = null;
    _persistSession();
    _log('본인 계정 인증 완료 (가입 축하)', 30, RewardSource.system);
    notifyListeners();
    unawaited(_runSerializedServerCall(
      () => boxRewardService.syncDemoActionOnServer('complete_casual_verification'),
    ));
  }

  // ════════════════════════════════════════
  // 일일 / 주간 초기화 (상자 유효기간)
  // ════════════════════════════════════════

  /// 앱 실행 중 초기화 시각(06:00)이 지나면 자동 반영되도록 주기적으로 확인
  void startResetWatcher({Duration interval = const Duration(seconds: 30)}) {
    _resetWatcher?.cancel();
    _resetWatcher = Timer.periodic(interval, (_) => refreshResets());
  }

  /// 초기화 시각이 지났으면 리셋 적용 후 화면 갱신. 리셋이 일어났으면 true
  bool refreshResets() {
    final changed = _applyResetsIfNeeded();
    if (changed) notifyListeners();
    return changed;
  }

  /// 상태 변경 전 항상 호출 — 만료된 상자 제거 + 지난 주기의 미션으로 보상을 받지 못하게 함
  bool _applyResetsIfNeeded() {
    final now = _now();
    var changed = _purgeExpiredBoxes() > 0;

    final weekStart = ResetCycle.weeklyPeriodStart(now);
    if (weekStart.isAfter(_weeklyStart)) {
      _weeklyStart = weekStart;
      weeklyMissions = MockData.weeklyMissions();
      weekMissionBoxesEarned = 0;
      changed = true;
    }

    final dayStart = ResetCycle.dailyPeriodStart(now);
    if (dayStart.isAfter(_dailyStart)) {
      _dailyStart = dayStart;
      // 보유 상자는 06:00에 소멸하지 않음 (받은 시점부터 24시간 개별 유효기간)
      todayBoxesEarned = 0;
      todayMissionBoxesEarned = 0;
      dailyMissions = MockData.dailyMissions();
      _dailyClearCounted = false;
      dailyAdRouletteUsed = 0;
      dailyAdRouletteCycleKey = _cycleKey(dayStart);
      todayPlayMinutes = 0;
      claimedPlaySteps.clear();
      todayPlayCycleKey = _cycleKey(dayStart);
      dailyExtraPlayMinutes = 0;
      dailyExtraPlayMinutesCycleKey = _cycleKey(dayStart);
      dailyQuizPlayed = 0;
      dailyQuizAdUnlocked = 0;
      dailyQuizCycleKey = _cycleKey(dayStart);
      currentQuiz = null;
      lastQuizResult = null;
      changed = true;
    }
    return changed;
  }

  // ════════════════════════════════════════
  // 상자 & 일일·주간 미션함
  // ════════════════════════════════════════

  /// 시간 보상 상자 적립 (일일 시간 보상 한도 20개 적용). 실제 지급된 개수 반환
  int _grantBoxes(int count) {
    final granted = min(count, remainingDailyBoxes);
    todayBoxesEarned += granted;
    _addBoxes(_normalBoxExpiries, granted);
    return granted;
  }

  void _grantMissionReward(Mission mission) {
    mission.claimed = true;
    _addBoxes(_normalBoxExpiries, mission.rewardBoxes);
    todayMissionBoxesEarned += mission.rewardBoxes;
    if (mission.period == MissionPeriod.weekly) {
      weekMissionBoxesEarned += mission.rewardBoxes;
    }
    _persistSession();
  }

  /// 달성한 미션 보상(상자) 수령 — 시간 보상 20개 한도에 영향받지 않고 전량 별도 지급
  int claimMission(Mission mission) {
    if (_applyResetsIfNeeded()) {
      notifyListeners();
      return 0; // 초기화로 해당 미션이 만료됨
    }
    if (!mission.canClaim) return 0;
    _grantMissionReward(mission);
    notifyListeners();
    return mission.rewardBoxes;
  }

  /// P1-08: 달성한 미션 보상(상자) 서버 수령 (미배포/오프라인 시 로컬 Fallback)
  /// 낙관적 업데이트(Optimistic Update)로 버튼 터치 즉시(0ms) 화면에 반영 후 백그라운드 서버 기록
  Future<int> claimMissionAsync(Mission mission) async {
    if (_applyResetsIfNeeded()) {
      notifyListeners();
      return 0;
    }
    if (!mission.canClaim) return 0;

    // 1. UI 딜레이 완전 제거: 로컬 즉각 지급 및 화면 갱신 (0ms 반응)
    _pendingBoxOps++;
    _grantMissionReward(mission);
    final invPayload = _inventorySyncPayload();
    final missionPayload = _missionSyncPayload();
    final targetMinBoxes = normalBoxes;
    final targetMinGolden = goldenBoxes;
    notifyListeners();

    final periodStr = mission.period == MissionPeriod.daily ? 'daily' : 'weekly';
    try {
      final serverBoxes = await _runSerializedServerCall(() async {
        final claimed = await boxRewardService.claimMissionRewardOnServer(
          mission.id,
          periodStr,
        );
        if (claimed != null && claimed > 0) {
          if (!boxRewardService.isMock) {
            await boxRewardService.syncDemoActionOnServer(
              'ensure_min_inventory',
              {
                'minBoxes': targetMinBoxes,
                'minGoldenBoxes': targetMinGolden,
                ...invPayload,
              },
            );
          }
          return claimed;
        }

        // 데모 매치 완주나 시간 스킵 등으로 서버 미션 문서가 미완료 상태인 경우에도
        // 서버 상자 잔액, 미션 진행도/수령 상태, 원장(users/{uid}/ledger)을 즉시 동기화
        if (!boxRewardService.isMock && mission.rewardBoxes > 0) {
          await boxRewardService.syncDemoActionOnServer(
            'claim_demo_mission_boxes',
            {
              'count': mission.rewardBoxes,
              'description': '[미션 보상] ${mission.title} (+${mission.rewardBoxes}상자)',
              ...missionPayload,
              ...invPayload,
            },
          );
        }
        return null;
      });
      if (serverBoxes != null && serverBoxes > 0) {
        return serverBoxes;
      }
    } catch (e) {
      debugPrint('[AppState] claimMissionAsync server call error: $e');
    } finally {
      _pendingBoxOps = max(0, _pendingBoxOps - 1);
    }

    return mission.rewardBoxes;
  }

  /// 수령 가능한 미션 전체를 한 번에 수령 ([period] 지정 시 해당 주기만). 받은 총 상자 수 반환
  int claimAllMissions({MissionPeriod? period}) {
    _applyResetsIfNeeded();
    final claimable = _allMissions
        .where((m) => m.canClaim && (period == null || m.period == period))
        .toList();
    if (claimable.isEmpty) {
      notifyListeners();
      return 0;
    }
    int total = 0;
    for (final m in claimable) {
      _grantMissionReward(m);
      total += m.rewardBoxes;
    }
    notifyListeners();
    return total;
  }

  /// P1-08: 수령 가능한 미션 전체 서버 일괄 수령 (미배포/오프라인 시 로컬 Fallback)
  /// 낙관적 업데이트(Optimistic Update)로 0ms 즉각 지급
  Future<int> claimAllMissionsAsync({MissionPeriod? period}) async {
    _applyResetsIfNeeded();
    final claimable = _allMissions
        .where((m) => m.canClaim && (period == null || m.period == period))
        .toList();
    if (claimable.isEmpty) {
      notifyListeners();
      return 0;
    }

    // 1. UI 딜레이 완전 제거: 모든 미션 즉각 수령 처리 및 화면 갱신
    _pendingBoxOps++;
    int total = 0;
    for (final m in claimable) {
      _grantMissionReward(m);
      total += m.rewardBoxes;
    }
    final invPayload = _inventorySyncPayload();
    final missionPayload = _missionSyncPayload();
    final targetMinBoxes = normalBoxes;
    final targetMinGolden = goldenBoxes;
    notifyListeners();

    final periodStr = period == null
        ? null
        : (period == MissionPeriod.daily ? 'daily' : 'weekly');
    try {
      final serverBoxes = await _runSerializedServerCall(() async {
        final claimed = await boxRewardService.claimAllMissionsOnServer(periodStr);
        if (claimed != null && claimed > 0) {
          if (!boxRewardService.isMock) {
            await boxRewardService.syncDemoActionOnServer(
              'ensure_min_inventory',
              {
                'minBoxes': targetMinBoxes,
                'minGoldenBoxes': targetMinGolden,
                ...invPayload,
              },
            );
          }
          return claimed;
        }

        // 데모 매치 완주 등으로 서버 미션 문서가 미완료여서 0이 반환된 경우에도
        // 서버 상자 잔액, 미션 진행도/수령 상태, 원장(users/{uid}/ledger)을 즉시 동기화
        if (!boxRewardService.isMock && total > 0) {
          await boxRewardService.syncDemoActionOnServer(
            'claim_demo_mission_boxes',
            {
              'count': total,
              'description': '[미션 일괄 수령] ${claimable.length}개 미션 완료 (+$total상자)',
              ...missionPayload,
              ...invPayload,
            },
          );
        }
        return null;
      });
      if (serverBoxes != null && serverBoxes > 0) {
        return serverBoxes;
      }
    } catch (e) {
      debugPrint('[AppState] claimAllMissionsAsync server call error: $e');
    } finally {
      _pendingBoxOps = max(0, _pendingBoxOps - 1);
    }

    return total;
  }

  /// 개봉 시 가장 먼저 소멸할(오래된) 상자부터 사용.
  /// 개봉 다이얼로그·황금상자 광고 시청 도중 만료되는 경우를 위해 1분 유예
  /// (실서비스에서는 서버가 만료 판정)
  static const _openGrace = Duration(minutes: 1);

  /// [expiry] 지정 시 해당 소멸 시각의 상자를, 미지정 시 가장 먼저 소멸할 상자를 사용
  void _consumeBox(List<DateTime> expiries, [DateTime? expiry]) {
    final cutoff = _now().subtract(_openGrace);
    expiries.removeWhere((e) => !e.isAfter(cutoff));
    if (expiries.isNotEmpty) {
      expiries.sort();
      final idx = expiry == null ? -1 : expiries.indexOf(expiry);
      expiries.removeAt(idx >= 0 ? idx : 0);
    }
    _persistSession();
  }

  BoxOpenResult openNormalBox({DateTime? expiry}) {
    assert(_normalBoxExpiries.isNotEmpty);
    _consumeBox(_normalBoxExpiries, expiry);
    openedCount++;
    final raw = Economy.normalBoxMin +
        _rng.nextInt(Economy.normalBoxMax - Economy.normalBoxMin + 1);
    final pts = max(1, (raw * Economy.rewardRate).round());
    final golden = _rng.nextDouble() < Economy.goldenDropRate;
    if (golden) _addBoxes(_goldenBoxExpiries, 1); // 황금상자도 드롭 시점부터 24시간

    final popup = _rollPopupAdWithCooldown();

    // 매회 개봉마다 전체 기대확률 Economy.adOfferChance(20%)로 선택형 보너스 광고 제안
    // (단, 팝업 광고와 한 회차에 겹치지 않도록 조건부 확률로 분리)
    final conditionalOfferChance =
        (Economy.adOfferChance / max(0.01, 1.0 - Economy.popupAdChance))
            .clamp(0.0, 1.0);
    final offer = !popup && _rng.nextDouble() < conditionalOfferChance;

    _log('보급상자 개봉', pts, RewardSource.box);
    _persistSession();
    notifyListeners();
    return BoxOpenResult(
      points: pts,
      goldenDropped: golden,
      adOffered: offer,
      popupAd: popup,
    );
  }

  /// P1-09: 상자 개봉 및 포인트 원장(Ledger) 기록
  /// 낙관적 0ms 즉각 개봉 (딜레이 완전 제거) + 백그라운드 서버 원장 및 Firestore 잔액 동기화
  Future<BoxOpenResult> openNormalBoxAsync({DateTime? expiry}) async {
    assert(_normalBoxExpiries.isNotEmpty);
    _pendingBoxOps++;

    // 1. 0ms 완전 즉각 로컬 개봉 및 포인트/황금상자 산출 (체감 지연 0)
    final localRes = openNormalBox(expiry: expiry);
    final invPayload = _inventorySyncPayload();
    unawaited(AnalyticsService.logBoxOpened(
      points: localRes.points,
      popupAd: localRes.popupAd,
      goldenDropped: localRes.goldenDropped,
    ));

    // 2. 백그라운드 서버 Firestore 트랜잭션 동기화 (원장 불변 기록 및 잔액 차감)
    unawaited(_runSerializedServerCall(() async {
      try {
        if (!boxRewardService.isMock) {
          await boxRewardService.syncDemoActionOnServer('sync_box_opened', {
            'points': localRes.points,
            'goldenDropped': localRes.goldenDropped,
            'popupAdShown': localRes.popupAd,
            ...invPayload,
          });
        }
      } catch (e) {
        debugPrint('[AppState] background box open sync error: $e');
      } finally {
        _pendingBoxOps = max(0, _pendingBoxOps - 1);
      }
    }));

    return localRes;
  }

  /// 광고 시청 완료 후 호출 (로컬)
  int openGoldenBox({DateTime? expiry}) {
    assert(_goldenBoxExpiries.isNotEmpty);
    _consumeBox(_goldenBoxExpiries, expiry);
    final raw = Economy.goldenBoxMin +
        _rng.nextInt(Economy.goldenBoxMax - Economy.goldenBoxMin + 1);
    final pts = max(1, (raw * Economy.rewardRate).round());
    _log('비밀의 방 오픈', pts, RewardSource.golden);
    notifyListeners();
    return pts;
  }

  /// P1-09: 황금상자 개봉 및 원장 기록
  /// 낙관적 0ms 즉각 개봉 (딜레이 완전 제거) + 백그라운드 서버 원장 동기화
  Future<int> openGoldenBoxAsync({DateTime? expiry}) async {
    assert(_goldenBoxExpiries.isNotEmpty);
    _pendingBoxOps++;

    // 1. 0ms 완전 즉각 로컬 개봉 및 포인트 산출
    final pts = openGoldenBox(expiry: expiry);
    final invPayload = _inventorySyncPayload();
    unawaited(AnalyticsService.logGoldenBoxOpened(points: pts));

    // 2. 백그라운드 서버 Firestore 트랜잭션 동기화 (원장 불변 기록 및 잔액 차감)
    unawaited(_runSerializedServerCall(() async {
      try {
        if (!boxRewardService.isMock) {
          await boxRewardService.syncDemoActionOnServer('sync_golden_box_opened', {
            'points': pts,
            ...invPayload,
          });
        }
      } catch (e) {
        debugPrint('[AppState] background golden box open sync error: $e');
      } finally {
        _pendingBoxOps = max(0, _pendingBoxOps - 1);
      }
    }));

    return pts;
  }

  void claimAdOffer() {
    _log('선택형 보너스 광고', Economy.adOfferReward, RewardSource.ad);
    notifyListeners();
  }

  /// P1-09: 서버 측 Callable Function (`claimAdBonus`)을 통한 보너스 적립 및 원장 기록
  Future<int> claimAdOfferAsync() async {
    try {
      final serverRes = await _runSerializedServerCall(
        () => boxRewardService.claimAdBonusResultOnServer(),
      );
      if (serverRes != null) {
        if (serverRes.newPoints != null) {
          points = max(points, serverRes.newPoints!);
        } else {
          points += serverRes.pointsAdded;
        }
        _logOnly('선택형 보너스 광고 (서버 원장)', serverRes.pointsAdded, RewardSource.ad);
        await _persistSession();
        notifyListeners();
        return serverRes.pointsAdded;
      }
    } catch (e) {
      debugPrint('[AppState] claimAdOfferAsync exception: $e -> Fallback to local');
    }

    claimAdOffer();
    unawaited(_runSerializedServerCall(() async {
      if (!boxRewardService.isMock) {
        await boxRewardService.syncDemoActionOnServer('sync_ad_bonus', {
          'points': Economy.adOfferReward,
        });
      }
    }));
    return Economy.adOfferReward;
  }

  // ════════════════════════════════════════
  // 일일 출석 룰렛 & 특별 룰렛 (연속 3일+ 확률 드롭)
  // ════════════════════════════════════════

  int _weightedPick(List<int> weights) {
    final total = weights.reduce((a, b) => a + b);
    var pick = _rng.nextInt(total);
    for (var i = 0; i < weights.length; i++) {
      pick -= weights[i];
      if (pick < 0) return i;
    }
    return 0;
  }

  /// 1일 1회 일일 출석 룰렛 추첨 (연속 3일 이상 시 25% 확률로 특별 룰렛 티켓 드롭)
  DailyAttendanceSpinResult spinDailyAttendanceRoulette() {
    if (_applyResetsIfNeeded()) notifyListeners();
    assert(!attendedToday);
    final l = lastAttendance;
    // 직전 일일 주기(어제 06:00 ~ 오늘 06:00)에 출석했으면 연속 출석
    final prevStart = _dailyStart.subtract(const Duration(days: 1));
    final continued =
        l != null && !l.isBefore(prevStart) && l.isBefore(_dailyStart);
    final nextStreak = continued ? attendanceStreak + 1 : 1;

    final idx = _weightedPick(Economy.dailyRouletteWeights);
    final pts = Economy.dailyRouletteRewards[idx];
    final ticketDropped = nextStreak >= Economy.minStreakForSpecialTicket &&
        _rng.nextDouble() < Economy.specialTicketDropRate;

    return DailyAttendanceSpinResult(
      index: idx,
      points: pts,
      streak: nextStreak,
      specialTicketDropped: ticketDropped,
    );
  }

  /// 일일 출석 룰렛 회전 애니메이션 종료 후 실제 상태 반영
  void applyDailyAttendanceResult(DailyAttendanceSpinResult r) {
    attendanceStreak = r.streak;
    lastAttendance = _now();
    if (r.specialTicketDropped) {
      rouletteTickets++;
    }
    _log('일일 출석 룰렛 (${r.streak}일 연속)', r.points, RewardSource.attendance);
    notifyListeners();
    unawaited(_runSerializedServerCall(() async {
      if (!boxRewardService.isMock) {
        await boxRewardService.syncDemoActionOnServer('sync_roulette_reward', {
          'points': r.points,
          'streak': r.streak,
          'lastAttendanceIso': lastAttendance!.toIso8601String(),
          'rouletteTickets': rouletteTickets,
          'isSpecial': false,
          'description': '일일 출석 룰렛 (${r.streak}일 연속, +${r.points}P)',
        });
      }
    }));
  }

  /// 영상 광고 시청 후 1일 최대 2회 추가 룰렛 추첨 (매일 06:00 KST 초기화)
  DailyAttendanceSpinResult spinAdDailyRoulette() {
    if (_applyResetsIfNeeded()) notifyListeners();
    assert(dailyAdRouletteRemaining > 0);
    final idx = _weightedPick(Economy.dailyRouletteWeights);
    final pts = Economy.dailyRouletteRewards[idx];
    return DailyAttendanceSpinResult(
      index: idx,
      points: pts,
      streak: attendanceStreak,
      specialTicketDropped: false,
    );
  }

  /// 영상 광고 추가 룰렛 회전 애니메이션 종료 후 실제 상태 반영
  void applyAdDailyRouletteResult(DailyAttendanceSpinResult r) {
    if (_applyResetsIfNeeded()) {}
    final curKey = _cycleKey(_dailyStart);
    if (dailyAdRouletteCycleKey != curKey) {
      dailyAdRouletteCycleKey = curKey;
      dailyAdRouletteUsed = 0;
    }
    dailyAdRouletteUsed++;
    _log(
      '광고 추가 룰렛 ($dailyAdRouletteUsed/${Economy.dailyAdRouletteCap})',
      r.points,
      RewardSource.roulette,
    );
    notifyListeners();
    _persistSession();
    unawaited(_runSerializedServerCall(() async {
      if (!boxRewardService.isMock) {
        await boxRewardService.syncDemoActionOnServer('sync_roulette_reward', {
          'points': r.points,
          'isSpecial': false,
          'isAdSpin': true,
          'dailyAdRouletteUsed': dailyAdRouletteUsed,
          'dailyAdRouletteCycleKey': dailyAdRouletteCycleKey,
          'description':
              '광고 추가 룰렛 ($dailyAdRouletteUsed/${Economy.dailyAdRouletteCap}, +${r.points}P)',
        });
      }
    }));
  }

  /// 특별 룰렛 결과 인덱스 반환 (가중치 추첨)
  int spinSpecialRoulette() {
    assert(rouletteTickets > 0);
    rouletteTickets--;
    return _weightedPick(Economy.specialRouletteWeights);
  }

  void applySpecialRouletteReward(int index) {
    final pts = Economy.specialRouletteRewards[index];
    _log('특별 룰렛 당첨', pts, RewardSource.roulette);
    notifyListeners();
    unawaited(_runSerializedServerCall(() async {
      if (!boxRewardService.isMock) {
        await boxRewardService.syncDemoActionOnServer('sync_roulette_reward', {
          'points': pts,
          'rouletteTickets': rouletteTickets,
          'isSpecial': true,
          'watchedAd': true,
          'description': '특별 룰렛 당첨 (+${pts}P)',
        });
      }
    }));
  }

  // ════════════════════════════════════════
  // 게임 세션 (오늘 누적 플레이시간 적립 & 5분 게이지 보상 + 미션 진행도)
  // ════════════════════════════════════════

  void startGame() {
    if (!ownershipVerified) return; // 캐주얼 모드 5분 인증 전에는 적립 불가
    if (isPlaying) return;
    isPlaying = true;
    sessionMinutes = 0;
    queuedTimeBoxes = 0;
    _minuteCounter = 0;
    _sessionTimer = Timer.periodic(Economy.demoMinute, (_) => _tickMinute());
    notifyListeners();
  }

  void _tickMinute() {
    sessionMinutes++;
    // 파티 부스터 활성화 시 적립 속도 2배
    _minuteCounter += boosterActive ? Economy.partyBoosterMultiplier : 1;
    while (_minuteCounter >= Economy.minutesPerBox) {
      _minuteCounter -= Economy.minutesPerBox;
      queuedTimeBoxes++;
    }
    notifyListeners();
  }

  /// 게임 종료 감지 → 오늘 누적 플레이시간 반영 & 매치 기록 저장 & 일일·주간 미션 진행도 업데이트
  Settlement endGame() {
    _sessionTimer?.cancel();
    isPlaying = false;
    _applyResetsIfNeeded(); // 매치 종료 시점이 속한 일일·주간 주기에 반영
    final boosted = boosterActive;
    final validMatch = sessionMinutes >= Economy.minMatchMinutes;
    final multiplier = boosted ? Economy.runtimePartyBoosterMultiplier : 1;
    final addedMinutes = validMatch ? sessionMinutes * multiplier : 0;

    final curKey = _cycleKey(_dailyStart);
    if (todayPlayCycleKey != curKey) {
      todayPlayCycleKey = curKey;
      todayPlayMinutes = 0;
      claimedPlaySteps.clear();
    }
    if (validMatch && addedMinutes > 0) {
      todayPlayMinutes += addedMinutes;
    }

    final match = MockData.randomMatch(
      _rng,
      minutes: sessionMinutes,
      mode: joinedParty?.mode ?? '솔로',
      timeBoxesAwarded: 0,
      playMinutesGranted: addedMinutes,
      minMinutes: Economy.minMatchMinutes,
      partyVerified: boosted,
    );
    matches.insert(0, match);
    queuedTimeBoxes = 0;

    var newlyDone = 0;
    if (validMatch) {
      if (!firstMatchCrossChecked) {
        firstMatchCrossChecked = true;
      }
      newlyDone = _updateMissions(match, sessionMinutes);
    }

    _persistSession();
    notifyListeners();
    if (validMatch && !boxRewardService.isMock) {
      unawaited(_runSerializedServerCall(
        () => boxRewardService.syncDemoActionOnServer('sync_match_settlement', {
          'addedPlayMinutes': addedMinutes,
          'todayPlayMinutes': todayPlayMinutes,
          'todayPlayCycleKey': todayPlayCycleKey,
          ..._missionSyncPayload(),
          'match': {
            'id': match.id,
            'map': match.map,
            'mode': match.mode,
            'rank': match.rank,
            'kills': match.kills,
            'damage': match.damage,
            'minutes': match.survived.inMinutes,
            'playMinutesGranted': addedMinutes,
          },
        }),
      ));
    }
    return Settlement(
      match: match,
      addedPlayMinutes: addedMinutes,
      newlyCompletedMissions: newlyDone,
      boosted: boosted,
    );
  }

  /// 5분 단위 누적 플레이시간 게이지 노드 보상 즉시 수령 (로컬 즉시 반영)
  BoxOpenResult claimPlaytimeStep(int step) {
    _applyResetsIfNeeded();
    assert(canClaimPlayStep(step));
    final curKey = _cycleKey(_dailyStart);
    if (todayPlayCycleKey != curKey) {
      todayPlayCycleKey = curKey;
      todayPlayMinutes = 0;
      claimedPlaySteps.clear();
    }
    claimedPlaySteps.add(step);
    openedCount++;

    final minPts = Economy.runtimeNormalBoxMin;
    final maxPts = Economy.runtimeNormalBoxMax;
    final raw = minPts + _rng.nextInt(max(1, maxPts - minPts + 1));
    final pts = max(1, (raw * Economy.rewardRate).round());
    final golden = _rng.nextDouble() < Economy.runtimeGoldenDropRate;
    if (golden) _addBoxes(_goldenBoxExpiries, 1);

    final popup = _rollPopupAdWithCooldown();

    final conditionalOfferChance = (Economy.runtimeAdOfferChance /
            max(0.01, 1.0 - Economy.runtimePopupAdChance))
        .clamp(0.0, 1.0);
    final offer = !popup && _rng.nextDouble() < conditionalOfferChance;

    final minuteLabel = step * Economy.runtimeMinutesPerBox;
    _log('플레이 $minuteLabel분 보상', pts, RewardSource.box);
    _persistSession();
    notifyListeners();

    return BoxOpenResult(
      points: pts,
      goldenDropped: golden,
      adOffered: offer,
      popupAd: popup,
    );
  }

  /// 5분 단위 누적 플레이시간 게이지 노드 수령 + 백그라운드 서버 원장 동기화
  Future<BoxOpenResult?> claimPlaytimeStepAsync(int step) async {
    _applyResetsIfNeeded();
    if (!canClaimPlayStep(step)) return null;

    _isClaimingPlaytime = true;
    _pendingBoxOps++;
    final localRes = claimPlaytimeStep(step);
    final invPayload = _inventorySyncPayload();
    final playMinSnap = todayPlayMinutes;
    final playKeySnap = todayPlayCycleKey;
    final claimedStepsSnap = claimedPlaySteps.toList()..sort();
    unawaited(AnalyticsService.logBoxOpened(
      points: localRes.points,
      popupAd: localRes.popupAd,
      goldenDropped: localRes.goldenDropped,
    ));

    unawaited(_runSerializedServerCall(() async {
      try {
        if (!boxRewardService.isMock) {
          await boxRewardService.syncDemoActionOnServer('sync_playtime_reward', {
            'step': step,
            'points': localRes.points,
            'goldenDropped': localRes.goldenDropped,
            'popupAdShown': localRes.popupAd,
            'todayPlayMinutes': playMinSnap,
            'todayPlayCycleKey': playKeySnap,
            'claimedPlaySteps': claimedStepsSnap,
            ...invPayload,
          });
        }
      } catch (e) {
        debugPrint('[AppState] background playtime claim sync error: $e');
      } finally {
        _isClaimingPlaytime = false;
        _pendingBoxOps = max(0, _pendingBoxOps - 1);
      }
    }));

    return localRes;
  }

  /// 보상형 광고 1회 시청 후 대기 없이 보급상자 최대 5개 한 번에 개봉
  /// - AdMob 전면 광고 45초 쿨다운에 걸리지 않고, 보상형 1회(~18원) vs 평균 12.5P로 확정 흑자
  Future<BatchRewardResult?> openNormalBoxesBatchWithAdAsync({
    int maxCount = Economy.batchClaimMaxCount,
  }) async {
    _applyResetsIfNeeded();
    final count = min(normalBoxes, max(1, maxCount));
    if (count <= 0) return null;

    _pendingBoxOps++;
    final perItem = <int>[];
    var totalPts = 0;
    var goldenCount = 0;

    for (var i = 0; i < count; i++) {
      _consumeBox(_normalBoxExpiries);
      openedCount++;
      final minPts = Economy.runtimeNormalBoxMin;
      final maxPts = Economy.runtimeNormalBoxMax;
      final raw = minPts + _rng.nextInt(max(1, maxPts - minPts + 1));
      final pts = max(1, (raw * Economy.rewardRate).round());
      perItem.add(pts);
      totalPts += pts;
      if (_rng.nextDouble() < Economy.runtimeGoldenDropRate) {
        goldenCount++;
        _addBoxes(_goldenBoxExpiries, 1);
      }
    }

    _log('보급상자 $count개 일괄 개봉 (광고)', totalPts, RewardSource.box);
    final invPayload = _inventorySyncPayload();
    _persistSession();
    notifyListeners();

    unawaited(_runSerializedServerCall(() async {
      try {
        if (!boxRewardService.isMock) {
          await boxRewardService.syncDemoActionOnServer(
            'sync_batch_box_opened',
            {
              'count': count,
              'points': totalPts,
              'goldenDroppedCount': goldenCount,
              ...invPayload,
            },
          );
        }
      } catch (e) {
        debugPrint('[AppState] background batch box open sync error: $e');
      } finally {
        _pendingBoxOps = max(0, _pendingBoxOps - 1);
      }
    }));

    return BatchRewardResult(
      count: count,
      totalPoints: totalPts,
      goldenDroppedCount: goldenCount,
      perItemPoints: perItem,
    );
  }

  /// 보상형 광고 1회 시청 후 대기 없이 해금된 5분 플레이 보상 최대 5개 한 번에 수령
  Future<BatchRewardResult?> claimPlaytimeStepsBatchWithAdAsync({
    int maxCount = Economy.batchClaimMaxCount,
  }) async {
    _applyResetsIfNeeded();
    final curKey = _cycleKey(_dailyStart);
    if (todayPlayCycleKey != curKey) {
      todayPlayCycleKey = curKey;
      todayPlayMinutes = 0;
      claimedPlaySteps.clear();
    }

    final targets = <int>[];
    for (var step = 1; step <= unlockedPlayRewardSteps; step++) {
      if (!claimedPlaySteps.contains(step)) {
        targets.add(step);
        if (targets.length >= maxCount) break;
      }
    }
    if (targets.isEmpty) return null;

    _isClaimingPlaytime = true;
    _pendingBoxOps++;
    final perItem = <int>[];
    var totalPts = 0;
    var goldenCount = 0;

    for (final step in targets) {
      claimedPlaySteps.add(step);
      openedCount++;
      final minPts = Economy.runtimeNormalBoxMin;
      final maxPts = Economy.runtimeNormalBoxMax;
      final raw = minPts + _rng.nextInt(max(1, maxPts - minPts + 1));
      final pts = max(1, (raw * Economy.rewardRate).round());
      perItem.add(pts);
      totalPts += pts;
      if (_rng.nextDouble() < Economy.runtimeGoldenDropRate) {
        goldenCount++;
        _addBoxes(_goldenBoxExpiries, 1);
      }
    }

    _log('플레이시간 보상 ${targets.length}개 일괄 수령 (광고)', totalPts, RewardSource.box);
    final invPayload = _inventorySyncPayload();
    final playMinSnap = todayPlayMinutes;
    final playKeySnap = todayPlayCycleKey;
    final claimedStepsSnap = claimedPlaySteps.toList()..sort();
    _persistSession();
    notifyListeners();

    unawaited(_runSerializedServerCall(() async {
      try {
        if (!boxRewardService.isMock) {
          await boxRewardService.syncDemoActionOnServer(
            'sync_batch_playtime_reward',
            {
              'steps': targets,
              'points': totalPts,
              'goldenDroppedCount': goldenCount,
              'todayPlayMinutes': playMinSnap,
              'todayPlayCycleKey': playKeySnap,
              'claimedPlaySteps': claimedStepsSnap,
              ...invPayload,
            },
          );
        }
      } catch (e) {
        debugPrint('[AppState] background batch playtime claim sync error: $e');
      } finally {
        _isClaimingPlaytime = false;
        _pendingBoxOps = max(0, _pendingBoxOps - 1);
      }
    }));

    return BatchRewardResult(
      count: targets.length,
      totalPoints: totalPts,
      goldenDroppedCount: goldenCount,
      perItemPoints: perItem,
    );
  }
  Future<bool> expandDailyPlayMinutesWithAdAsync() async {
    _applyResetsIfNeeded();
    if (!canExpandDailyPlayMinutes) return false;
    final curKey = _cycleKey(_dailyStart);
    final current =
        dailyExtraPlayMinutesCycleKey == curKey ? dailyExtraPlayMinutes : 0;
    dailyExtraPlayMinutes = min(
      Economy.dailyExtraPlayMinutesMaxTotal,
      current + Economy.dailyExtraPlayMinutesBonus,
    );
    dailyExtraPlayMinutesCycleKey = curKey;
    _persistSession();
    notifyListeners();
    if (!boxRewardService.isMock) {
      await _runSerializedServerCall(
        () => boxRewardService
            .syncDemoActionOnServer('expand_daily_playtime_cap'),
      );
    }
    return true;
  }

  /// 일일 배그 OX 퀴즈 제출 및 보상 지급
  /// - 정답: 플레이시간 5분 보상과 완전 동일한 조건 (1~4P, 10% 비밀의 방 열쇠, 35% 전면광고, 20% 선택형 보너스 광고)
  /// - 오답: 소량 참여 보상(1P) 지급 (광고·열쇠 없음)
  Future<QuizAnswerResult?> submitDailyQuizAsync(bool selectedAnswer) async {
    _applyResetsIfNeeded();
    if (!canAnswerDailyQuiz) return null;

    final curKey = _cycleKey(_dailyStart);
    if (dailyQuizCycleKey != curKey) {
      dailyQuizCycleKey = curKey;
      dailyQuizPlayed = 0;
      dailyQuizAdUnlocked = 0;
    }

    final quiz = getActiveQuiz();
    final isCorrect = quiz.answer == selectedAnswer;

    dailyQuizPlayed++;
    recentQuizIds.remove(quiz.id);
    recentQuizIds.add(quiz.id);
    // 최근 40문항 유지 → 60문항 풀에서 연속/단기 중복 방지
    if (recentQuizIds.length > 40) {
      recentQuizIds.removeRange(0, recentQuizIds.length - 40);
    }

    int pts;
    bool golden = false;
    bool popup = false;
    bool offer = false;

    if (isCorrect) {
      openedCount++;
      final minPts = Economy.runtimeNormalBoxMin;
      final maxPts = Economy.runtimeNormalBoxMax;
      final raw = minPts + _rng.nextInt(max(1, maxPts - minPts + 1));
      pts = max(1, (raw * Economy.rewardRate).round());
      golden = _rng.nextDouble() < Economy.runtimeGoldenDropRate;
      if (golden) _addBoxes(_goldenBoxExpiries, 1);

      popup = _rng.nextDouble() < Economy.runtimePopupAdChance;
      if (popup) popupAdsShown++;

      final conditionalOfferChance = (Economy.runtimeAdOfferChance /
              max(0.01, 1.0 - Economy.runtimePopupAdChance))
          .clamp(0.0, 1.0);
      offer = !popup && _rng.nextDouble() < conditionalOfferChance;

      _log('배그 OX 퀴즈 정답', pts, RewardSource.box);
    } else {
      pts = Economy.quizWrongConsolationPoints;
      _log('배그 OX 퀴즈 참여 보상', pts, RewardSource.system);
    }

    final result = QuizAnswerResult(
      question: quiz,
      selectedAnswer: selectedAnswer,
      isCorrect: isCorrect,
      points: pts,
      goldenDropped: golden,
      adOffered: offer,
      popupAd: popup,
    );
    lastQuizResult = result;

    _pendingBoxOps++;
    final invPayload = _inventorySyncPayload();
    final quizCycleSnap = dailyQuizCycleKey;
    final quizPlayedSnap = dailyQuizPlayed;
    final quizUnlockedSnap = dailyQuizAdUnlocked;

    _persistSession();
    notifyListeners();

    unawaited(_runSerializedServerCall(() async {
      try {
        if (!boxRewardService.isMock) {
          await boxRewardService.syncDemoActionOnServer('sync_quiz_reward', {
            'quizId': quiz.id,
            'isCorrect': isCorrect,
            'points': pts,
            'goldenDropped': golden,
            'dailyQuizCycleKey': quizCycleSnap,
            'dailyQuizPlayed': quizPlayedSnap,
            'dailyQuizAdUnlocked': quizUnlockedSnap,
            ...invPayload,
          });
        }
      } catch (e) {
        debugPrint('[AppState] background quiz reward sync error: $e');
      } finally {
        _pendingBoxOps = max(0, _pendingBoxOps - 1);
      }
    }));

    return result;
  }

  /// 영상 광고 시청 완료 후 오늘 배그 OX 퀴즈 1문제 추가 해금 (하루 최대 1회)
  Future<bool> unlockExtraQuizWithAdAsync() async {
    _applyResetsIfNeeded();
    if (!canUnlockExtraQuizWithAd) return false;

    final curKey = _cycleKey(_dailyStart);
    if (dailyQuizCycleKey != curKey) {
      dailyQuizCycleKey = curKey;
      dailyQuizPlayed = 0;
      dailyQuizAdUnlocked = 0;
    }

    dailyQuizAdUnlocked++;
    lastQuizResult = null;
    currentQuiz = _pickNextRandomQuiz();

    _persistSession();
    notifyListeners();

    if (!boxRewardService.isMock) {
      unawaited(_runSerializedServerCall(
        () => boxRewardService.syncDemoActionOnServer('unlock_extra_quiz'),
      ));
    }
    return true;
  }

  /// 매치 결과를 일일·주간 미션에 반영. 새로 달성된 미션 수 반환
  int _updateMissions(MatchRecord m, int playedMinutes) {
    final before = _allMissions.where((x) => x.isCompleted).length;

    void add(Mission mission, int amount) {
      mission.progress = min(mission.target, mission.progress + amount);
    }

    for (final dm in dailyMissions) {
      switch (dm.id) {
        case 'first_match':
          add(dm, 1);
        case 'survive_60m':
        case 'survive_120m':
          add(dm, playedMinutes);
        case 'kills_5':
        case 'kills_12':
          add(dm, m.kills);
        case 'damage_1500':
          add(dm, m.damage);
        case 'top10_3':
          if (m.rank <= 10) add(dm, 1);
        case 'win_1':
          if (m.rank == 1) add(dm, 1);
      }
    }

    final newPlayDay = _lastPlayedDayStart != _dailyStart;
    _lastPlayedDayStart = _dailyStart;
    for (final wm in weeklyMissions) {
      switch (wm.id) {
        case 'w_play_days_5':
          if (newPlayDay) add(wm, 1);
        case 'w_survive_600m':
          add(wm, playedMinutes);
        case 'w_kills_50':
          add(wm, m.kills);
        case 'w_damage_10000':
          add(wm, m.damage);
        case 'w_top10_15':
          if (m.rank <= 10) add(wm, 1);
        case 'w_win_3':
          if (m.rank == 1) add(wm, 1);
      }
    }
    _checkDailyClear();

    final after = _allMissions.where((x) => x.isCompleted).length;
    return after - before;
  }

  /// 일일 미션 8종을 모두 달성한 날 → 주간 '일일 미션 올클리어' 진행도 +1 (하루 1회)
  void _checkDailyClear() {
    if (_dailyClearCounted) return;
    if (dailyMissions.isEmpty || !dailyMissions.every((d) => d.isCompleted)) return;
    _dailyClearCounted = true;
    for (final wm in weeklyMissions.where((w) => w.id == 'w_daily_clear_3')) {
      wm.progress = min(wm.target, wm.progress + 1);
    }
  }

  // ════════════════════════════════════════
  // 파티
  // ════════════════════════════════════════

  void requestJoin(PartyPost post) {
    if (!ownershipVerified || post.platform != pubgPlatform) return; // 본인 인증 전 / 타 플랫폼 참가 불가
    post.requested = true;
    notifyListeners();
    // 모집자가 수락했다고 가정 (데모)
    Future<void>.delayed(const Duration(seconds: 2), () {
      if (!parties.contains(post) || post.isFull || joinedParty != null) {
        post.requested = false;
        notifyListeners();
        return;
      }
      post.currentMembers++;
      if (myStats != null && !post.members.contains(myStats!)) {
        post.members.add(myStats!);
      }
      joinedParty = post;
      notifyListeners();
    });
  }

  void createParty({
    required String mode,
    required List<String> tags,
    required String memo,
  }) {
    if (!ownershipVerified) return; // 본인 계정 인증 전에는 파티 생성 불가
    final post = PartyPost(
      id: 'my-${DateTime.now().millisecondsSinceEpoch}',
      leader: myStats!,
      mode: mode,
      maxMembers: mode == '듀오' ? 2 : 4,
      currentMembers: 1,
      tags: tags,
      memo: memo,
      createdAt: DateTime.now(),
      platform: pubgPlatform,
      isMine: true,
      members: myStats != null ? [myStats!] : null,
    );
    parties.insert(0, post);
    joinedParty = post;
    notifyListeners();
    // 참가 요청 도착 시뮬레이션
    Future<void>.delayed(const Duration(seconds: 3), () {
      if (joinedParty != post) return;
      incomingRequests.add(MockData.randomRequester(_rng));
      notifyListeners();
    });
  }

  void respondRequest(PlayerStats p, {required bool accept}) {
    incomingRequests.remove(p);
    if (accept && joinedParty != null && !joinedParty!.isFull) {
      joinedParty!.currentMembers++;
      if (!joinedParty!.members.contains(p)) {
        joinedParty!.members.add(p);
      }
    }
    notifyListeners();
  }

  void leaveParty() {
    final p = joinedParty;
    if (p == null) return;
    if (p.isMine) {
      parties.remove(p);
    } else {
      p.currentMembers = max(1, p.currentMembers - 1);
      p.requested = false;
      if (myStats != null) {
        p.members.remove(myStats!);
      }
    }
    joinedParty = null;
    incomingRequests.clear();
    notifyListeners();
  }

  // ════════════════════════════════════════
  // 스토어 (수동 검수 → 발급)
  // ════════════════════════════════════════

  /// P3-04: 서버 트랜잭션 기반 상품권 교환 신청 (포인트 홀드 → 수동 검수 대기)
  /// 성공 시 null 반환, 실패 시 사용자 안내 오류 메시지 반환
  Future<String?> requestExchangeAsync(GiftCard card) async {
    if (points < card.pricePoints) {
      return '보유 포인트가 부족합니다.';
    }

    if (boxRewardService.isMock) {
      final ok = exchange(card);
      return ok ? null : '교환 신청에 실패했습니다.';
    }

    try {
      final res = await _runSerializedServerCall(
        () => boxRewardService.requestRedemptionOnServer(card.id),
      );
      if (res != null && res['success'] == true) {
        final rawOrder = res['order'];
        if (rawOrder is Map) {
          final order = ExchangeOrder.fromServerMap(
            Map<String, dynamic>.from(rawOrder),
            MockData.giftCards,
          );
          orders.removeWhere((o) => o.id == order.id);
          orders.insert(0, order);
        }
        final serverPts = (res['newPoints'] as num?)?.toInt();
        if (serverPts != null) {
          points = serverPts;
        } else {
          points = max(0, points - card.pricePoints);
        }
        logs.insert(
          0,
          RewardLog(
            at: _now(),
            title: '${card.title} 교환 신청 (포인트 홀드)',
            points: -card.pricePoints,
            source: RewardSource.exchange,
          ),
        );
        _persistSession();
        notifyListeners();
        return null;
      }
      return '서버 교환 신청에 실패했습니다. 잠시 후 다시 시도해주세요.';
    } catch (e) {
      debugPrint('[AppState] requestExchangeAsync error: $e');
      return '교환 신청 중 오류가 발생했습니다.';
    }
  }

  /// P3-04: 서버에서 내 상품권 교환 내역(검수 중 / 발급 완료 / 반려·환불) 동기화
  Future<void> refreshOrdersFromServer() async {
    if (boxRewardService.isMock) return;
    try {
      final rawList = await boxRewardService.fetchUserRedemptionsOnServer();
      if (rawList == null) return;
      final parsed = rawList
          .map((m) => ExchangeOrder.fromServerMap(m, MockData.giftCards))
          .toList();
      orders
        ..clear()
        ..addAll(parsed);
      notifyListeners();
    } catch (e) {
      debugPrint('[AppState] refreshOrdersFromServer notice: $e');
    }
  }

  bool exchange(GiftCard card) {
    if (points < card.pricePoints) return false;
    final order = ExchangeOrder(
      id: 'ord-${DateTime.now().millisecondsSinceEpoch}',
      card: card,
      at: DateTime.now(),
    );
    orders.insert(0, order);
    _log('${card.title} 교환', -card.pricePoints, RewardSource.exchange);
    notifyListeners();
    if (!boxRewardService.isMock) {
      unawaited(_runSerializedServerCall(
        () => boxRewardService.syncDemoActionOnServer('sync_exchange', {
          'amount': card.pricePoints,
          'description': '${card.title} 교환 (-${card.pricePoints}P)',
        }),
      ));
    }
    Future<void>.delayed(Economy.demoReviewDelay, () {
      order.status = OrderStatus.issued;
      order.pin = MockData.giftPin(_rng);
      notifyListeners();
    });
    return true;
  }

  // ════════════════════════════════════════
  // 데모용
  // ════════════════════════════════════════

  /// 데모: 오늘 누적 플레이시간 추가 (로컬 + 서버 Firestore 동기화)
  void debugAddPlayMinutes(int minutes) {
    if (minutes <= 0) return;
    _applyResetsIfNeeded();
    final curKey = _cycleKey(_dailyStart);
    if (todayPlayCycleKey != curKey) {
      todayPlayCycleKey = curKey;
      todayPlayMinutes = 0;
      claimedPlaySteps.clear();
    }
    todayPlayMinutes += minutes;
    _persistSession();
    notifyListeners();
    if (!boxRewardService.isMock) {
      unawaited(_runSerializedServerCall(
        () => boxRewardService.syncDemoActionOnServer('add_play_minutes', {
          'minutes': minutes,
          'todayPlayMinutes': todayPlayMinutes,
          'todayPlayCycleKey': todayPlayCycleKey,
        }),
      ));
    }
  }

  void debugAddBoxes(int n) {
    final granted = _grantBoxes(n);
    notifyListeners();
    if (granted > 0) {
      _pendingBoxOps++;
      final invPayload = _inventorySyncPayload();
      unawaited(_runSerializedServerCall(() async {
        try {
          await boxRewardService.syncDemoActionOnServer('add_boxes', {
            'count': granted,
            ...invPayload,
          });
        } finally {
          _pendingBoxOps = max(0, _pendingBoxOps - 1);
        }
      }));
    }
  }

  /// 데모: 황금상자 추가 (로컬 + 서버 Firestore 동기화)
  void debugAddGoldenBoxes(int n) {
    if (n <= 0) return;
    _pendingBoxOps++;
    _addBoxes(_goldenBoxExpiries, n);
    final invPayload = _inventorySyncPayload();
    notifyListeners();
    unawaited(_runSerializedServerCall(() async {
      try {
        await boxRewardService.syncDemoActionOnServer('add_golden_boxes', {
          'count': n,
          ...invPayload,
        });
      } finally {
        _pendingBoxOps = max(0, _pendingBoxOps - 1);
      }
    }));
  }

  void debugAddPoints(int n) {
    _log('[데모] 포인트 지급', n, RewardSource.system);
    notifyListeners();
    if (n > 0) {
      unawaited(_runSerializedServerCall(
        () => boxRewardService.syncDemoActionOnServer('add_points', {'amount': n}),
      ));
    }
  }

  /// 데모: 가상 시간을 [d]만큼 앞당김 (상자 24시간 유효기간 확인용)
  void debugAdvanceTime(Duration d) {
    _debugTimeOffset += d;
    _applyResetsIfNeeded();
    notifyListeners();
  }

  /// 데모: 다음 일일 초기화(06:00) 시각으로 시간을 건너뜀 → 일일 미션·한도·출석 초기화
  void debugResetDaily() {
    _debugTimeOffset += timeUntilDailyReset + const Duration(seconds: 1);
    _applyResetsIfNeeded();
    notifyListeners();
  }

  /// 데모: 다음 주간 초기화 시각으로 시간을 건너뜀 → 주간 미션 초기화 (일일 초기화도 함께 발생)
  void debugResetWeekly() {
    _debugTimeOffset += timeUntilWeeklyReset + const Duration(seconds: 1);
    _applyResetsIfNeeded();
    notifyListeners();
  }

  /// 데모: 보유 포인트·상자·티켓·계정은 그대로 유지한 채
  /// 일일·주간 미션 진행도, 플레이시간 구간·광고 확장, 출석·광고 룰렛, 배그 OX 퀴즈를 한 번에 모두 초기화 (로컬 + 서버 동기화)
  Future<void> debugResetAllProgress() async {
    final gen = ++_resetGeneration;
    _isResettingProgress = true;

    _sessionTimer?.cancel();
    _sessionTimer = null;
    isPlaying = false;
    sessionMinutes = 0;
    queuedTimeBoxes = 0;
    _minuteCounter = 0;

    // 가상 시간 오프셋을 실제 KST 시각으로 복귀해 서버 주기와 일치시킴
    _debugTimeOffset = Duration.zero;
    final now = _now();
    _dailyStart = ResetCycle.dailyPeriodStart(now);
    _weeklyStart = ResetCycle.weeklyPeriodStart(now);
    final curDailyKey = _cycleKey(_dailyStart);

    // 1) 일일·주간 미션 진행도 및 수령 상태 전체 초기화
    dailyMissions = MockData.dailyMissions();
    weeklyMissions = MockData.weeklyMissions();
    todayMissionBoxesEarned = 0;
    weekMissionBoxesEarned = 0;
    _dailyClearCounted = false;
    _lastPlayedDayStart = null;

    // 2) 시간 구간 진행도 (플레이시간 게이지·구간 수령·광고 한도 확장) 초기화
    todayPlayMinutes = 0;
    claimedPlaySteps.clear();
    todayPlayCycleKey = curDailyKey;
    dailyExtraPlayMinutes = 0;
    dailyExtraPlayMinutesCycleKey = curDailyKey;
    todayBoxesEarned = 0;

    // 3) 출석 룰렛 & 영상 광고 추가 룰렛 횟수 초기화
    lastAttendance = null;
    attendanceStreak = 0;
    dailyAdRouletteUsed = 0;
    dailyAdRouletteCycleKey = curDailyKey;

    // 4) 배그 OX 퀴즈 풀이 횟수·광고 해금·문항 상태 초기화
    dailyQuizPlayed = 0;
    dailyQuizAdUnlocked = 0;
    dailyQuizCycleKey = curDailyKey;
    recentQuizIds.clear();
    lastQuizResult = null;
    currentQuiz = _pickNextRandomQuiz();

    _purgeExpiredBoxes();
    notifyListeners();

    try {
      await _persistSession();
      if (!boxRewardService.isMock) {
        await _runSerializedServerCall(
          () => boxRewardService.syncDemoActionOnServer('reset_all_progress'),
        );
        // 직전 스냅샷 지연 도착으로 인한 역전 방지 여유 구간
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
    } catch (e) {
      debugPrint('[AppState] debugResetAllProgress server sync notice: $e');
    } finally {
      if (_resetGeneration == gen) {
        _isResettingProgress = false;
      }
    }
  }

  void debugCompleteAllMissions() {
    for (final dm in dailyMissions) {
      dm.progress = dm.target;
    }
    _checkDailyClear();
    _persistSession();
    notifyListeners();
    unawaited(_runSerializedServerCall(
      () => boxRewardService.syncDemoActionOnServer('complete_missions', {'period': 'daily'}),
    ));
  }

  void debugCompleteWeeklyMissions() {
    for (final wm in weeklyMissions) {
      wm.progress = wm.target;
    }
    _persistSession();
    notifyListeners();
    unawaited(_runSerializedServerCall(
      () => boxRewardService.syncDemoActionOnServer('complete_missions', {'period': 'weekly'}),
    ));
  }

  void debugSetStreak3() {
    attendanceStreak = max(2, attendanceStreak);
    // 직전 일일 주기(어제 06:00 ~ 오늘 06:00)에 출석한 것으로 설정
    lastAttendance = _dailyStart.subtract(const Duration(minutes: 1));
    _persistSession();
    notifyListeners();
  }

  void debugGiveTicket() {
    rouletteTickets++;
    _persistSession();
    notifyListeners();
  }

  /// 데모: 캐주얼 모드 5분 생존 매치 감지 시뮬레이션 -> 정식 인증 승격!
  void debugSimulateCasualMatchPass() {
    completeCasualVerification();
  }

  /// 데모: 인증 유저 <-> 미인증 유저 상태 즉시 토글
  void debugToggleOwnership() {
    ownershipVerified = !ownershipVerified;
    if (ownershipVerified) {
      casualVerificationStartedAt = null;
    }
    _persistSession();
    notifyListeners();
  }

  /// 데모: 온보딩 현재 단계 1칸만 스킵 (본인인증 → 계정생성 → 플랫폼 → PUBG 연결 순)
  void debugSkipCurrentOnboardingStep() {
    if (!phoneVerified) {
      userName ??= '데모테스터';
      phone ??= '01000000000';
      phoneVerified = true;
    } else if (username == null) {
      username = 'demo_user';
    } else if (!isPlatformLinked) {
      pubgPlatform = PubgPlatform.steam;
      steamId = '76561198000000001';
      steamName = 'Demo_Steam';
    } else if (pubgNickname == null) {
      pubgNickname = 'Demo_Hunter';
      myStats ??= MockData.playerFor(pubgNickname!, _rng);
      ownershipVerified = true;
      playtimeCrossChecked = true;
      firstMatchCrossChecked = true;
      casualVerificationStartedAt = null;
      unawaited(_syncDemoAccountToCloud(startListener: true));
    }
    _persistSession();
    notifyListeners();
  }

  /// 데모: 온보딩 전체 스킵 후 즉시 홈 화면 진입 (이미 입력한 단계 정보는 보존)
  void debugSkipOnboarding({bool verified = true}) {
    username ??= 'demo_user';
    userName ??= '데모테스터';
    phone ??= '01000000000';
    phoneVerified = true;
    if (!isPlatformLinked) {
      pubgPlatform = PubgPlatform.steam;
      steamId ??= '76561198000000001';
      steamName ??= 'Demo_Steam';
    }
    pubgNickname ??= 'Demo_Hunter';
    myStats ??= MockData.playerFor(pubgNickname!, _rng);
    ownershipVerified = verified;
    playtimeCrossChecked = verified;
    firstMatchCrossChecked = verified;
    casualVerificationStartedAt = null;
    _persistSession();
    notifyListeners();
    unawaited(_syncDemoAccountToCloud(startListener: true));
  }

  Future<void> _syncDemoAccountToCloud({bool startListener = false}) async {
    try {
      await authRepository.ensureUserDocExists(
        pubgPlatform: pubgPlatform.shard,
        pubgNickname: pubgNickname,
        steamId: steamId,
        steamName: steamName,
        steamAvatarUrl: steamAvatarUrl,
        kakaoId: kakaoId,
        kakaoName: kakaoName,
      );
      if (startListener) {
        _listenToUserDoc();
      }
    } catch (_) {}
  }

  /// 온보딩(회원가입 첫 화면)으로 초기화 + Firebase 로그아웃 + 로컬 캐시 삭제
  Future<void> debugLogout() async {
    _userDocSub?.cancel();
    _userDocSub = null;
    _matchesSub?.cancel();
    _matchesSub = null;
    _ledgerSub?.cancel();
    _ledgerSub = null;
    _didInitialInventorySync = false;
    _pendingBoxOps = 0;
    _isClaimingPlaytime = false;
    authRepository.signOut(); // Firebase Auth 세션 종료
    phoneVerified = false;
    username = null;
    pubgPlatform = PubgPlatform.steam;
    steamId = null;
    steamName = null;
    steamAvatarUrl = null;
    steamProfile = null;
    kakaoId = null;
    kakaoName = null;
    ownershipVerified = false;
    userRole = 'user';
    playtimeCrossChecked = false;
    firstMatchCrossChecked = false;
    userName = null;
    phone = null;
    pubgNickname = null;
    myStats = null;
    casualVerificationStartedAt = null;
    partyPreferences = const PartyPreferences();
    _resetAccountDataOnly();

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.clear();
      await prefs.setBool(_prefDarkMode, isDarkMode);
      await prefs.setBool(_prefPushEnabled, pushEnabled);
      await prefs.setBool(_prefAlarmPopupEnabled, alarmPopupEnabled);
      await prefs.setBool(_prefAlarmVibrationEnabled, alarmVibrationEnabled);
    } catch (_) {}

    notifyListeners();
  }

  /// 회원 탈퇴 (스토어 필수 정책 P2-12)
  /// - Firebase Auth 및 Firestore 유저 데이터/서브컬렉션 영구 삭제
  /// - 보유 포인트, 상자, 전적 데이터 및 로컬 영구 세션 완전 파기
  /// - 온보딩 화면으로 즉시 전환
  Future<void> deleteAccount() async {
    _userDocSub?.cancel();
    _userDocSub = null;
    _matchesSub?.cancel();
    _matchesSub = null;
    _ledgerSub?.cancel();
    _ledgerSub = null;
    _didInitialInventorySync = false;
    _pendingBoxOps = 0;
    _isClaimingPlaytime = false;

    // 1. Firebase Auth 및 Firestore 데이터 영구 삭제 (서버 Admin SDK + 클라이언트 이중 삭제)
    try {
      await boxRewardService.deleteAccountOnServer();
    } catch (_) {}
    try {
      await authRepository.deleteAccount();
    } catch (_) {}

    // 2. 인메모리 유저 계정 및 플랫폼 식별값 초기화
    phoneVerified = false;
    username = null;
    pubgPlatform = PubgPlatform.steam;
    steamId = null;
    steamName = null;
    steamAvatarUrl = null;
    steamProfile = null;
    kakaoId = null;
    kakaoName = null;
    ownershipVerified = false;
    userRole = 'user';
    playtimeCrossChecked = false;
    firstMatchCrossChecked = false;
    userName = null;
    phone = null;
    pubgNickname = null;
    myStats = null;
    casualVerificationStartedAt = null;
    partyPreferences = const PartyPreferences();

    // 3. 재화·상자·룰렛·만료 큐 완전 파기
    points = 0;
    todayBoxesEarned = 0;
    todayMissionBoxesEarned = 0;
    weekMissionBoxesEarned = 0;
    openedCount = 0;
    popupAdsShown = 0;
    lastPopupAdShownAt = null;
    claimsSinceLastPopupAd = 0;
    attendanceStreak = 0;
    rouletteTickets = 0;
    dailyAdRouletteUsed = 0;
    dailyAdRouletteCycleKey = '';
    todayPlayMinutes = 0;
    claimedPlaySteps.clear();
    todayPlayCycleKey = '';
    dailyExtraPlayMinutes = 0;
    dailyExtraPlayMinutesCycleKey = '';
    dailyQuizPlayed = 0;
    dailyQuizAdUnlocked = 0;
    dailyQuizCycleKey = '';
    recentQuizIds.clear();
    currentQuiz = null;
    lastQuizResult = null;
    lastAttendance = null;
    _normalBoxExpiries.clear();
    _goldenBoxExpiries.clear();
    logs.clear();
    dailyMissions = MockData.dailyMissions();
    weeklyMissions = MockData.weeklyMissions();

    // 4. 로컬 영구 저장소 SharedPreferences 완전 파기
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.clear();
      await prefs.setBool(_prefDarkMode, isDarkMode);
      await prefs.setBool(_prefPushEnabled, pushEnabled);
      await prefs.setBool(_prefAlarmPopupEnabled, alarmPopupEnabled);
      await prefs.setBool(_prefAlarmVibrationEnabled, alarmVibrationEnabled);
    } catch (_) {}

    notifyListeners();
  }

  void _log(String title, int pts, RewardSource src) {
    points += pts;
    _logOnly(title, pts, src);
  }

  /// 서버에서 이미 newPoints를 반영한 경우 points 중복 가산 없이 로그만 기록
  void _logOnly(String title, int pts, RewardSource src) {
    logs.insert(
        0, RewardLog(at: DateTime.now(), title: title, points: pts, source: src));
    _persistSession();
  }

  @override
  void dispose() {
    _sessionTimer?.cancel();
    _resetWatcher?.cancel();
    _userDocSub?.cancel();
    _matchesSub?.cancel();
    _ledgerSub?.cancel();
    super.dispose();
  }
}

/// provider 패키지 없이 상태를 하위 위젯에 전달
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
      : super(notifier: state);

  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  static AppState read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
