import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart';

import '../config/economy.dart';
import '../data/mock_data.dart';
import '../models/models.dart';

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

  /// 3.4 선택형 고단가 광고 제안 여부
  final bool adOffered;
}

/// 게임 종료 시 정산(몰아보기) 데이터
class Settlement {
  const Settlement({
    required this.match,
    required this.timeBoxes,
    required this.missionBoxes,
    required this.boosted,
  });

  final MatchRecord match;
  final int timeBoxes;
  final int missionBoxes;
  final bool boosted;

  int get total => timeBoxes + missionBoxes;
}

/// 앱 전체 상태. 실제 서비스에서는 백엔드 API 호출로 대체됩니다.
/// (보상 계산은 반드시 서버에서 해야 함 - 클라이언트는 표시만)
class AppState extends ChangeNotifier {
  final _rng = Random();

  // ── 계정 ──
  bool phoneVerified = false;
  String? userName;
  String? phone;
  String? steamId;
  String? steamName;
  String? pubgNickname;
  bool ownershipVerified = false;
  PlayerStats? myStats;

  bool get onboarded => phoneVerified && steamId != null && ownershipVerified;

  // ── 포인트/상자 ──
  int points = 0;
  int todayBoxesEarned = 0;
  int normalBoxes = 0;
  int goldenBoxes = 0;
  int openedCount = 0;
  int popupAdsShown = 0;
  final List<RewardLog> logs = [];

  int get remainingDailyBoxes => max(0, Economy.dailyBoxCap - todayBoxesEarned);

  // ── 출석 ──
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
  int queuedTimeBoxes = 0; // 게임 중 큐 적립
  int _minuteCounter = 0;
  Timer? _sessionTimer;
  final List<MatchRecord> matches = [];

  // ── 파티 ──
  final List<PartyPost> parties = MockData.parties();
  PartyPost? joinedParty;
  final List<PlayerStats> incomingRequests = [];

  bool get boosterActive => joinedParty != null && joinedParty!.currentMembers >= 2;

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

  /// Steam OpenID 로그인 (목업)
  Future<void> linkSteam() async {
    await Future<void>.delayed(const Duration(milliseconds: 900));
    steamId = '7656119${1000000000 + _rng.nextInt(899999999)}';
    steamName = 'steam_user_${_rng.nextInt(9000) + 1000}';
    notifyListeners();
  }

  /// PUBG 닉네임 소유 검증 (목업)
  /// 실제: PUBG API 플레이어 조회 + Steam 보유 게임/플레이 시간 대조
  Future<bool> verifyPubgNickname(String nickname) async {
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    if (nickname.trim().length < 3) return false;
    pubgNickname = nickname.trim();
    ownershipVerified = true;
    myStats = MockData.playerFor(pubgNickname!, _rng);
    _log('가입 축하 포인트', 100, RewardSource.system);
    notifyListeners();
    return true;
  }

  // ════════════════════════════════════════
  // 상자
  // ════════════════════════════════════════

  /// 상자 적립 (일일 한도 적용). 실제 지급된 개수 반환
  int _grantBoxes(int count) {
    final granted = min(count, remainingDailyBoxes);
    todayBoxesEarned += granted;
    normalBoxes += granted;
    return granted;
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
    // 팝업 광고가 뜬 회차에는 보너스 광고 제안을 생략해 광고가 연달아 뜨지 않게 함
    final offer = !popup &&
        openedCount % Economy.adOfferEvery == 0 &&
        _rng.nextDouble() < Economy.adOfferChance;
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
    _log('보너스 광고 시청', Economy.adOfferReward, RewardSource.ad);
    notifyListeners();
  }

  // ════════════════════════════════════════
  // 출석 / 룰렛
  // ════════════════════════════════════════

  void attend() {
    if (attendedToday) return;
    final l = lastAttendance;
    final yesterday = DateTime.now().subtract(const Duration(days: 1));
    final continued = l != null &&
        l.year == yesterday.year &&
        l.month == yesterday.month &&
        l.day == yesterday.day;
    attendanceStreak = continued ? attendanceStreak + 1 : 1;
    lastAttendance = DateTime.now();
    _log('출석 체크 ($attendanceStreak일차)', Economy.attendancePoints,
        RewardSource.attendance);
    if (attendanceStreak % Economy.streakForRouletteTicket == 0) {
      rouletteTickets++;
    }
    notifyListeners();
  }

  /// 룰렛 결과 인덱스 반환 (가중치 추첨)
  int spinRoulette() {
    assert(rouletteTickets > 0);
    rouletteTickets--;
    final total = Economy.rouletteWeights.reduce((a, b) => a + b);
    var pick = _rng.nextInt(total);
    var idx = 0;
    for (var i = 0; i < Economy.rouletteWeights.length; i++) {
      pick -= Economy.rouletteWeights[i];
      if (pick < 0) {
        idx = i;
        break;
      }
    }
    return idx;
  }

  void applyRouletteReward(int index) {
    _log('특별 룰렛', Economy.rouletteRewards[index], RewardSource.roulette);
    notifyListeners();
  }

  // ════════════════════════════════════════
  // 게임 세션 (데스크톱 컴패니언/서버 매치 감지 시뮬레이션)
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
    // 부스터: n배 속도 (일일 한도는 동일)
    _minuteCounter += boosterActive ? Economy.partyBoosterMultiplier : 1;
    if (_minuteCounter >= Economy.minutesPerBox) {
      _minuteCounter -= Economy.minutesPerBox;
      if (queuedTimeBoxes + todayBoxesEarned < Economy.dailyBoxCap) {
        queuedTimeBoxes++;
      }
    }
    notifyListeners();
  }

  /// 게임 종료 감지 → 매치 결과 조회 → 정산
  Settlement endGame() {
    _sessionTimer?.cancel();
    isPlaying = false;
    final boosted = boosterActive;
    final match = MockData.randomMatch(
      _rng,
      minutes: sessionMinutes,
      mode: joinedParty?.mode ?? '솔로',
      boxRule: (rank, kills) => Economy.missionBoxes(rank: rank, kills: kills),
      minMinutes: Economy.minMatchMinutes,
      partyVerified: boosted,
    );
    final timeBoxes = _grantBoxes(queuedTimeBoxes);
    final missionBoxes = _grantBoxes(match.boxesAwarded);
    matches.insert(0, match);
    queuedTimeBoxes = 0;
    notifyListeners();
    return Settlement(
      match: match,
      timeBoxes: timeBoxes,
      missionBoxes: missionBoxes,
      boosted: boosted,
    );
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
    }
    notifyListeners();
  }

  void leaveParty() {
    final p = joinedParty;
    if (p == null) return;
    if (p.isMine) {
      parties.remove(p);
    } else {
      p.currentMembers--;
      p.requested = false;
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
    lastAttendance = lastAttendance?.subtract(const Duration(days: 1));
    notifyListeners();
  }

  void debugGiveTicket() {
    rouletteTickets++;
    notifyListeners();
  }

  void _log(String title, int pts, RewardSource src) {
    points += pts;
    logs.insert(0, RewardLog(at: DateTime.now(), title: title, points: pts, source: src));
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
