import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart';

import '../config/economy.dart';
import '../data/mock_data.dart';
import '../models/models.dart';
import '../models/steam_profile.dart';
import '../repositories/repositories.dart';
import '../utils/party_match.dart';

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
    required this.timeBoxes,
    required this.newlyCompletedMissions,
    required this.boosted,
  });

  final MatchRecord match;
  final int timeBoxes;
  final int newlyCompletedMissions;
  final bool boosted;

  int get total => timeBoxes;
}

/// 앱 전체 상태. 실제 서비스에서는 백엔드 API 호출로 대체됩니다.
/// (보상 계산은 반드시 서버에서 해야 함 - 클라이언트는 표시만)
class AppState extends ChangeNotifier {
  AppState({AuthRepository? authRepository})
      : authRepository = authRepository ?? _defaultAuthRepository();

  static AuthRepository _defaultAuthRepository() {
    try {
      return FirebaseAuthRepository();
    } catch (_) {
      return MockAuthRepository();
    }
  }

  final AuthRepository authRepository;
  final _rng = Random();

  // ── 계정 ──
  bool phoneVerified = false;
  String? userName;
  String? phone;
  String? steamId;
  String? steamName;
  String? steamAvatarUrl;
  SteamProfile? steamProfile;
  String? pubgNickname;
  bool ownershipVerified = false;

  /// 1단계 즉시 검증: Steam 최근 2주 플레이시간 ↔ PUBG 최근 14일 매치 시간 대조
  bool playtimeCrossChecked = false;

  /// 2단계 자동 확정: 가입 후 첫 매치 플레이 시 Steam 세션/증가분 ↔ PUBG 매치 시각 교차검증
  bool firstMatchCrossChecked = false;
  PlayerStats? myStats;

  bool get onboarded => phoneVerified && steamId != null && ownershipVerified;

  // ── 포인트/상자 ──
  int points = 0;
  /// 매치 생존 5분당 받는 시간 보상 상자 (일일 최대 20개 한도)
  int todayBoxesEarned = 0;
  /// 일일 미션으로 받은 상자 (시간 보상 20개 한도에 영향받지 않고 별도 지급)
  int todayMissionBoxesEarned = 0;
  int normalBoxes = 0;
  int goldenBoxes = 0;
  int openedCount = 0;
  int popupAdsShown = 0;
  final List<RewardLog> logs = [];

  int get remainingDailyBoxes => max(0, Economy.dailyBoxCap - todayBoxesEarned);

  /// 오늘 획득한 총 상자 수 (시간 보상 + 미션 보상 합계)
  int get totalBoxesEarnedToday => todayBoxesEarned + todayMissionBoxesEarned;

  // ── 일일 미션함 ──
  List<DailyMission> dailyMissions = MockData.dailyMissions();

  int get claimableMissionCount =>
      dailyMissions.where((m) => m.canClaim).length;

  /// 지금 수령 가능한 미션 상자 합계
  int get claimableMissionBoxes => dailyMissions
      .where((m) => m.canClaim)
      .fold(0, (sum, m) => sum + m.rewardBoxes);

  // ── 출석 룰렛 & 특별 룰렛 ──
  DateTime? lastAttendance;
  int attendanceStreak = 0;
  int rouletteTickets = 0;

  bool get attendedToday {
    final l = lastAttendance;
    if (l == null) return false;
    final n = DateTime.now();
    return l.year == n.year && l.month == n.month && l.day == n.day;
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

  // ── 스토어 ──
  final List<ExchangeOrder> orders = [];

  // ════════════════════════════════════════
  // 온보딩
  // ════════════════════════════════════════

  void verifyPhone({required String name, required String phoneNumber}) {
    userName = name;
    phone = phoneNumber;
    phoneVerified = true;
    notifyListeners();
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
      notifyListeners();
      return true;
    }
    return false;
  }

  /// Steam OpenID 연동
  Future<void> linkSteam({SteamProfile? profile}) async {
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

    notifyListeners();
  }

  /// PUBG 닉네임 소유 검증 (목업)
  /// 1단계(가입 즉시): Steam GetRecentlyPlayedGames(2주 플레이시간) ↔ PUBG 최근 14일 매치 시간 대조
  /// 2단계(첫 매치 시): 백그라운드에서 Steam 실시간 세션/증가분 ↔ PUBG 신규 매치 타임스탬프 자동 확정
  Future<bool> verifyPubgNickname(String nickname) async {
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    if (nickname.trim().length < 3) return false;
    final isFirstTime = pubgNickname == null; // 최초 가입 여부 판단
    pubgNickname = nickname.trim();
    ownershipVerified = true;
    playtimeCrossChecked = true;
    myStats = MockData.playerFor(pubgNickname!, _rng);
    // 최초 가입 시에만 1회 지급 (온보딩 재실행 시 중복 방지)
    if (isFirstTime) {
      _log('가입 축하 포인트', 30, RewardSource.system);
    }
    notifyListeners();
    return true;
  }

  // ════════════════════════════════════════
  // 상자 & 일일 미션함
  // ════════════════════════════════════════

  /// 시간 보상 상자 적립 (일일 시간 보상 한도 20개 적용). 실제 지급된 개수 반환
  int _grantBoxes(int count) {
    final granted = min(count, remainingDailyBoxes);
    todayBoxesEarned += granted;
    normalBoxes += granted;
    return granted;
  }

  /// 일일 미션함에서 달성한 미션 보상(상자) 수령 — 시간 보상 20개 한도에 영향받지 않고 전량 별도 지급
  int claimMission(DailyMission mission) {
    if (!mission.canClaim) return 0;
    mission.claimed = true;
    normalBoxes += mission.rewardBoxes;
    todayMissionBoxesEarned += mission.rewardBoxes;
    notifyListeners();
    return mission.rewardBoxes;
  }

  /// 수령 가능한 미션 전체를 한 번에 수령. 받은 총 상자 수 반환
  int claimAllMissions() {
    final claimable = dailyMissions.where((m) => m.canClaim).toList();
    if (claimable.isEmpty) return 0;
    int total = 0;
    for (final m in claimable) {
      m.claimed = true;
      total += m.rewardBoxes;
    }
    normalBoxes += total;
    todayMissionBoxesEarned += total;
    notifyListeners();
    return total;
  }

  BoxOpenResult openNormalBox() {
    assert(normalBoxes > 0);
    normalBoxes--;
    openedCount++;
    final raw = Economy.normalBoxMin +
        _rng.nextInt(Economy.normalBoxMax - Economy.normalBoxMin + 1);
    final pts = max(1, (raw * Economy.rewardRate).round());
    final golden = _rng.nextDouble() < Economy.goldenDropRate;
    if (golden) goldenBoxes++;

    final popup = _rng.nextDouble() < Economy.popupAdChance;
    if (popup) popupAdsShown++;

    // 매회 개봉마다 전체 기대확률 Economy.adOfferChance(20%)로 선택형 보너스 광고 제안
    // (단, 팝업 광고와 한 회차에 겹치지 않도록 조건부 확률로 분리)
    final conditionalOfferChance =
        (Economy.adOfferChance / max(0.01, 1.0 - Economy.popupAdChance))
            .clamp(0.0, 1.0);
    final offer = !popup && _rng.nextDouble() < conditionalOfferChance;

    _log('리워드 상자 개봉', pts, RewardSource.box);
    notifyListeners();
    return BoxOpenResult(
      points: pts,
      goldenDropped: golden,
      adOffered: offer,
      popupAd: popup,
    );
  }

  /// 광고 시청 완료 후 호출
  int openGoldenBox() {
    assert(goldenBoxes > 0);
    goldenBoxes--;
    final raw = Economy.goldenBoxMin +
        _rng.nextInt(Economy.goldenBoxMax - Economy.goldenBoxMin + 1);
    final pts = max(1, (raw * Economy.rewardRate).round());
    _log('황금상자 개봉', pts, RewardSource.golden);
    notifyListeners();
    return pts;
  }

  void claimAdOffer() {
    _log('선택형 보너스 광고', Economy.adOfferReward, RewardSource.ad);
    notifyListeners();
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
    assert(!attendedToday);
    final l = lastAttendance;
    final yesterday = DateTime.now().subtract(const Duration(days: 1));
    final continued = l != null &&
        l.year == yesterday.year &&
        l.month == yesterday.month &&
        l.day == yesterday.day;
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
    lastAttendance = DateTime.now();
    if (r.specialTicketDropped) {
      rouletteTickets++;
    }
    _log('일일 출석 룰렛 (${r.streak}일 연속)', r.points, RewardSource.attendance);
    notifyListeners();
  }

  /// 특별 룰렛 결과 인덱스 반환 (가중치 추첨)
  int spinSpecialRoulette() {
    assert(rouletteTickets > 0);
    rouletteTickets--;
    return _weightedPick(Economy.specialRouletteWeights);
  }

  void applySpecialRouletteReward(int index) {
    _log('특별 룰렛 당첨', Economy.specialRouletteRewards[index], RewardSource.roulette);
    notifyListeners();
  }

  // ════════════════════════════════════════
  // 게임 세션 (생존 5분당 1개 시간 보상 + 일일 미션함 진행도 반영)
  // ════════════════════════════════════════

  void startGame() {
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
    // 파티 부스터 활성화 시 적립 속도 2배 (일일 상자 한도는 동일)
    _minuteCounter += boosterActive ? Economy.partyBoosterMultiplier : 1;
    while (_minuteCounter >= Economy.minutesPerBox) {
      _minuteCounter -= Economy.minutesPerBox;
      if (queuedTimeBoxes + todayBoxesEarned < Economy.dailyBoxCap) {
        queuedTimeBoxes++;
      }
    }
    notifyListeners();
  }

  /// 게임 종료 감지 → 시간 보상(5분당 1개) 정산 & 일일 미션함 진행도 업데이트
  Settlement endGame() {
    _sessionTimer?.cancel();
    isPlaying = false;
    final boosted = boosterActive;
    final validMatch = sessionMinutes >= Economy.minMatchMinutes;
    final timeBoxes = validMatch ? _grantBoxes(queuedTimeBoxes) : 0;

    final match = MockData.randomMatch(
      _rng,
      minutes: sessionMinutes,
      mode: joinedParty?.mode ?? '솔로',
      timeBoxesAwarded: timeBoxes,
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
      newlyDone = _updateDailyMissions(match, sessionMinutes);
    }

    notifyListeners();
    return Settlement(
      match: match,
      timeBoxes: timeBoxes,
      newlyCompletedMissions: newlyDone,
      boosted: boosted,
    );
  }

  int _updateDailyMissions(MatchRecord m, int playedMinutes) {
    var newlyCompleted = 0;
    for (final dm in dailyMissions) {
      final wasDone = dm.isCompleted;
      switch (dm.id) {
        case 'first_match':
          dm.progress = min(dm.target, dm.progress + 1);
        case 'survive_60m':
        case 'survive_120m':
          dm.progress = min(dm.target, dm.progress + playedMinutes);
        case 'kills_5':
        case 'kills_12':
          dm.progress = min(dm.target, dm.progress + m.kills);
        case 'damage_1500':
          dm.progress = min(dm.target, dm.progress + m.damage);
        case 'top10_3':
          if (m.rank <= 10) {
            dm.progress = min(dm.target, dm.progress + 1);
          }
        case 'win_1':
          if (m.rank == 1) {
            dm.progress = min(dm.target, dm.progress + 1);
          }
      }
      if (!wasDone && dm.isCompleted) {
        newlyCompleted++;
      }
    }
    return newlyCompleted;
  }

  // ════════════════════════════════════════
  // 파티
  // ════════════════════════════════════════

  void requestJoin(PartyPost post) {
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
    final post = PartyPost(
      id: 'my-${DateTime.now().millisecondsSinceEpoch}',
      leader: myStats!,
      mode: mode,
      maxMembers: mode == '듀오' ? 2 : 4,
      currentMembers: 1,
      tags: tags,
      memo: memo,
      createdAt: DateTime.now(),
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

  void debugAddBoxes(int n) {
    _grantBoxes(n);
    notifyListeners();
  }

  void debugAddPoints(int n) {
    _log('[데모] 포인트 지급', n, RewardSource.system);
    notifyListeners();
  }

  void debugResetDaily() {
    todayBoxesEarned = 0;
    todayMissionBoxesEarned = 0;
    dailyMissions = MockData.dailyMissions();
    lastAttendance = DateTime.now().subtract(const Duration(days: 1));
    notifyListeners();
  }

  void debugCompleteAllMissions() {
    for (final dm in dailyMissions) {
      dm.progress = dm.target;
    }
    notifyListeners();
  }

  void debugSetStreak3() {
    attendanceStreak = max(2, attendanceStreak);
    lastAttendance = DateTime.now().subtract(const Duration(days: 1));
    notifyListeners();
  }

  void debugGiveTicket() {
    rouletteTickets++;
    notifyListeners();
  }

  /// 온보딩(회원가입 첫 화면)으로 초기화 + Firebase 로그아웃
  void debugLogout() {
    authRepository.signOut(); // Firebase Auth 세션 종료
    phoneVerified = false;
    steamId = null;
    steamName = null;
    ownershipVerified = false;
    playtimeCrossChecked = false;
    firstMatchCrossChecked = false;
    userName = null;
    phone = null;
    pubgNickname = null;
    myStats = null;
    partyPreferences = const PartyPreferences();
    notifyListeners();
  }

  void _log(String title, int pts, RewardSource src) {
    points += pts;
    logs.insert(
        0, RewardLog(at: DateTime.now(), title: title, points: pts, source: src));
  }

  @override
  void dispose() {
    _sessionTimer?.cancel();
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
