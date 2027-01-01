import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playcash/config/economy.dart';
import 'package:playcash/data/mock_data.dart';
import 'package:playcash/main.dart';
import 'package:playcash/models/models.dart';
import 'package:playcash/models/steam_profile.dart';
import 'package:playcash/repositories/repositories.dart';
import 'package:playcash/screens/matches_screen.dart';
import 'package:playcash/screens/profile_screen.dart';
import 'package:playcash/services/steam_service.dart';
import 'package:playcash/state/app_state.dart';
import 'package:playcash/theme/app_theme.dart';
import 'package:playcash/widgets/supply_crate_icon.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});
  test('시간 보상 상자 한도(20개)를 채워도 일일 미션 상자는 한도 외로 추가 지급된다', () {
    final s = AppState();
    s.debugAddBoxes(Economy.dailyBoxCap + 10);
    expect(s.normalBoxes, Economy.dailyBoxCap);
    expect(s.remainingDailyBoxes, 0);

    // 한도가 0인 상태에서 일일 미션 달성 후 수령 시 그대로 추가 지급됨
    s.debugCompleteAllMissions();
    final firstMission = s.dailyMissions.first;
    final granted = s.claimMission(firstMission);
    expect(granted, firstMission.rewardBoxes);
    expect(s.normalBoxes, Economy.dailyBoxCap + firstMission.rewardBoxes);
  });

  test('일일 미션 일괄 수령(claimAllMissions) 시 달성된 모든 미션 상자가 한 번에 지급된다', () {
    final s = AppState();
    s.debugCompleteAllMissions();
    expect(s.claimableMissionBoxes, Economy.dailyMissionTotalBoxes);

    final granted = s.claimAllMissions();
    expect(granted, Economy.dailyMissionTotalBoxes);
    expect(s.normalBoxes, Economy.dailyMissionTotalBoxes);
    expect(s.claimableMissionCount, 0);
  });

  test('파티 매칭 선호(태그·모드·포지션) 저장 시 파티별 매칭률(%)이 계산된다', () {
    final s = AppState()
      ..myStats = const PlayerStats(
        nickname: 'Tester',
        tier: '다이아몬드 3',
        kda: 3.2,
        avgDamage: 400,
        avgRank: 7.0,
      );
    s.savePartyPreferences(
      const PartyPreferences(
        mode: '스쿼드',
        tags: {'#빡겜', '#마이크'},
        role: '서포트',
      ),
    );
    final topParty = s.parties.first; // 스쿼드, 다이아몬드 3, #빡겜 #마이크
    final lowParty = s.parties.last; // 듀오, 실버 4, #초보 #즐겜
    final topMatch = s.matchFor(topParty)!;
    final lowMatch = s.matchFor(lowParty)!;
    expect(topMatch.percent, greaterThan(lowMatch.percent));
    expect(topMatch.percent, greaterThanOrEqualTo(80));
  });

  test('상자 개봉 시 포인트가 오른다', () {
    final s = AppState()..debugAddBoxes(1);
    final r = s.openNormalBox();
    expect(s.points, r.points);
    expect(s.normalBoxes, 0);
  });

  test('고액권은 포인트 할인이 적용된다', () {
    final s = AppState()..debugAddPoints(100000);
    final card = MockData.giftCards.firstWhere((c) => c.id == 'cul-50k');
    expect(card.pricePoints, 49000);
    expect(s.exchange(card), isTrue);
    expect(s.points, 100000 - 49000);
  });

  testWidgets('온보딩 첫 화면(로그인)에서는 단계바가 숨겨지고 회원가입 클릭 시에만 노출된다', (tester) async {
    await tester.pumpWidget(PlayCashApp(state: AppState()));
    expect(find.text('PlayCash 로그인'), findsOneWidget);
    // 로그인 화면에서는 4단계 진행바가 표시되지 않음
    expect(find.text('전화인증'), findsNothing);

    await tester.tap(find.text('로그인'));
    await tester.pumpAndSettle();
    expect(find.text('필수 입력입니다'), findsWidgets);

    // 팝업 닫고 회원가입 버튼 클릭 시 4단계 진행바('전화인증') 노출 확인
    await tester.tap(find.text('확인'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('회원가입'));
    await tester.pumpAndSettle();
    expect(find.text('전화인증'), findsOneWidget);
  });

  testWidgets('온보딩 데모 도구로 단계별 스킵 및 전체 스킵하여 홈 진입이 가능하다', (tester) async {
    final s = AppState();
    await tester.pumpWidget(PlayCashApp(state: s));
    expect(s.phoneVerified, isFalse);

    // 로그인/가입 단계에서 '이 단계만 스킵' 시 플랫폼 연결 단계로 이동
    await tester.tap(find.text('이 단계만 스킵'));
    await tester.pumpAndSettle();
    expect(s.phoneVerified, isTrue);
    expect(s.steamId, isNull);

    // '전체 스킵' 시 즉시 온보딩 완료 및 정식 인증 상태로 홈 화면 진입
    await tester.tap(find.text('전체 스킵'));
    await tester.pumpAndSettle();
    expect(s.onboarded, isTrue);
    expect(s.ownershipVerified, isTrue);
    expect(find.text('오늘 플레이시간'), findsOneWidget);
  });

  test('Steam OpenID URL 생성 및 리다이렉트 URL에서 SteamID64 추출 검증', () {
    final authUrl = SteamService.buildOpenIdUrl();
    expect(authUrl.host, 'steamcommunity.com');
    expect(authUrl.queryParameters['openid.mode'], 'checkid_setup');
    expect(authUrl.queryParameters['openid.return_to'], 'https://playcash-app.web.app/auth/steam/callback');

    // 리다이렉트 URL에서 17자리 ID 추출
    const redirectUrl =
        'https://playcash-app.web.app/auth/steam/callback?openid.ns=http%3A%2F%2Fspecs.openid.net%2Fauth%2F2.0&openid.mode=id_res&openid.claimed_id=https%3A%2F%2Fsteamcommunity.com%2Fopenid%2Fid%2F76561198034201089';
    final extracted = SteamService.extractSteamId(redirectUrl);
    expect(extracted, '76561198034201089');

    // 직접 17자리 숫자를 입력한 경우도 추출
    expect(SteamService.extractSteamId('76561198034201089'), '76561198034201089');

    // AppState에 SteamProfile 연동 반영 검증
    final s = AppState();
    s.linkSteam(
      profile: const SteamProfile(
        steamId: '76561198034201089',
        personaName: 'ProPlayer_KR',
        avatarUrl: 'https://avatars.steamstatic.com/test.jpg',
        isPublic: true,
      ),
    );
    expect(s.steamId, '76561198034201089');
    expect(s.steamName, 'ProPlayer_KR');
    expect(s.steamAvatarUrl, 'https://avatars.steamstatic.com/test.jpg');
  });

  testWidgets('P1-14 내 정보 화면에서 서비스 이용약관 및 개인정보 처리방침 바텀시트가 열린다', (tester) async {
    final state = AppState();
    state.debugSkipOnboarding();

    await tester.pumpWidget(
      AppScope(
        state: state,
        child: const MaterialApp(
          home: ProfileScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 아래로 스크롤하여 약관 및 정책 섹션 노출
    await tester.scrollUntilVisible(
      find.text('약관 및 정책 (P1-14)'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    // 약관 및 정책 섹션 확인
    expect(find.text('약관 및 정책 (P1-14)'), findsOneWidget);
    expect(find.text('서비스 이용약관'), findsOneWidget);
    expect(find.text('개인정보 처리방침'), findsOneWidget);

    // 서비스 이용약관 탭 클릭
    await tester.tap(find.text('서비스 이용약관'));
    await tester.pumpAndSettle();

    // 약관 바텀시트 열림 확인
    expect(find.text('확인 완료'), findsOneWidget);
    expect(find.textContaining('제1조 (목적)'), findsOneWidget);

    // 개인정보 처리방침 탭 전환 클릭
    await tester.tap(find.widgetWithText(GestureDetector, '개인정보 처리방침').last);
    await tester.pumpAndSettle();

    expect(find.textContaining('1. 수집하는 개인정보 항목'), findsOneWidget);

    // 바텀시트 닫기
    await tester.tap(find.text('확인 완료'));
    await tester.pumpAndSettle();

    expect(find.text('확인 완료'), findsNothing);
  });

  testWidgets('P2-12 회원 탈퇴 팝업이 뜨고 탈퇴 시 모든 데이터와 세션이 초기화된다', (tester) async {
    final state = AppState();
    state.debugSkipOnboarding();
    state.debugAddBoxes(5);
    state.debugAddPoints(1000);
    expect(state.onboarded, isTrue);
    expect(state.points, 1000);
    expect(state.normalBoxes, 5);

    await tester.pumpWidget(
      AppScope(
        state: state,
        child: const MaterialApp(
          home: ProfileScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 아래로 스크롤하여 계정 관리 섹션 노출
    await tester.scrollUntilVisible(
      find.text('계정 관리 (P2-12)'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    expect(find.text('회원 탈퇴'), findsOneWidget);

    // 회원 탈퇴 버튼 클릭
    await tester.tap(find.text('회원 탈퇴'));
    await tester.pumpAndSettle();

    // 탈퇴 경고 다이얼로그 확인
    expect(find.text('정말 탈퇴하시겠습니까?'), findsOneWidget);
    expect(find.textContaining('보유 포인트: 1,000 P'), findsOneWidget);
    expect(find.text('영구 탈퇴하기'), findsOneWidget);

    // 취소 클릭 테스트
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(find.text('정말 탈퇴하시겠습니까?'), findsNothing);
    expect(state.onboarded, isTrue);

    // 다시 열어서 영구 탈퇴 실행
    await tester.tap(find.text('회원 탈퇴'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('영구 탈퇴하기'));
    await tester.pumpAndSettle();

    // 상태 완전 초기화 검증
    expect(state.onboarded, isFalse);
    expect(state.phoneVerified, isFalse);
    expect(state.pubgNickname, isNull);
    expect(state.points, 0);
    expect(state.normalBoxes, 0);
    expect(state.goldenBoxes, 0);
  });

  testWidgets('OP.GG/DAK.GG 스타일 매치 기록: 가입 전 전적과 가입 후 보상 매치가 구분 표시되고 상세 영수증이 열린다',
      (tester) async {
    final state = AppState();
    state.debugSkipOnboarding();

    state.myStats = const PlayerStats(
      nickname: 'TGLTN',
      tier: '크리스탈 4',
      kda: 3.8,
      avgDamage: 480,
      avgRank: 4.5,
      rankPoint: 2697,
      bestTier: '크리스탈 4',
      rankedMode: '경쟁전 스쿼드',
      isOfficialTier: true,
    );

    final preMatch = MatchRecord.fromMap({
      'matchId': 'pre-1',
      'mapName': 'Baltic_Main',
      'gameMode': 'squad-fpp',
      'winPlace': 2,
      'totalTeams': 25,
      'kills': 5,
      'assists': 2,
      'dbnos': 4,
      'headshotKills': 2,
      'longestKill': 185,
      'damage': 620,
      'timeSurvivedSec': 1520,
      'totalDistanceM': 4200,
      'teammates': [
        {'name': 'Shrimzy', 'kills': 4, 'assists': 2, 'dbnos': 3, 'damage': 510, 'timeSurvivedSec': 1500},
        {'name': 'GustavIRL', 'kills': 2, 'assists': 3, 'dbnos': 2, 'damage': 390, 'timeSurvivedSec': 1480},
      ],
      'isPreSignup': true,
      'rewardStatus': 'PRE_SIGNUP',
      'boxesGranted': 0,
      'playedAt': DateTime.now().subtract(const Duration(hours: 5)).toIso8601String(),
    });

    final postMatch = MatchRecord.fromMap({
      'matchId': 'post-1',
      'mapName': 'Tiger_Main',
      'gameMode': 'squad',
      'winPlace': 1,
      'totalTeams': 25,
      'kills': 8,
      'assists': 3,
      'dbnos': 6,
      'headshotKills': 4,
      'longestKill': 240,
      'damage': 940,
      'timeSurvivedSec': 1800,
      'totalDistanceM': 5500,
      'isPreSignup': false,
      'rewardStatus': 'REWARDED',
      'boxesGranted': 6,
      'playedAt': DateTime.now().subtract(const Duration(minutes: 20)).toIso8601String(),
    });

    expect(preMatch.map, '에란겔');
    expect(preMatch.mode, '스쿼드 FPP');
    expect(preMatch.isPreSignup, isTrue);
    expect(preMatch.isRewarded, isFalse);

    expect(postMatch.map, '태이고');
    expect(MatchRecord.normalizeMapName('태고'), '태이고');
    expect(MatchRecord.normalizeMapName('Tiger_Main'), '태이고');
    expect(postMatch.isPreSignup, isFalse);
    expect(postMatch.isRewarded, isTrue);
    expect(postMatch.boxesAwarded, 6);

    state.matches.addAll([postMatch, preMatch]);

    await tester.pumpWidget(
      AppScope(
        state: state,
        child: const MaterialApp(
          home: MatchesScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 공식 경쟁전 티어·RP 배지 및 상단 매치 배지 확인
    expect(find.text('크리스탈 4'), findsOneWidget);
    expect(find.text('2,697 RP'), findsOneWidget);
    expect(find.text('플레이시간 적립'), findsOneWidget);
    expect(find.text('+30분'), findsOneWidget);

    // '가입 전 전적 (1)' 필터 탭 클릭 시 가입 전 매치 및 팀원 이름 칩 노출
    await tester.tap(find.text('가입 전 전적 (1)'));
    await tester.pumpAndSettle();
    expect(find.text('가입 전 매치'), findsOneWidget);
    expect(find.text('Shrimzy · 4킬'), findsOneWidget);
    expect(find.text('GustavIRL · 2킬'), findsOneWidget);
    expect(find.text('플레이시간 적립'), findsNothing);

    // 매치 카드 클릭 시 DAK.GG 전투 상세 기록, 팀원 전적 목록, PlayCash 보상 영수증 바텀시트 오픈
    await tester.tap(find.text('가입 전 매치'));
    await tester.pumpAndSettle();
    expect(find.text('전투 상세 기록 (DAK.GG / PUBG 공식 API)'), findsOneWidget);
    expect(find.text('함께 플레이한 팀원 목록 (총 3명)'), findsOneWidget);
    expect(find.text('Shrimzy'), findsOneWidget);
    expect(find.text('가입 이전 플레이 (보상 대상 아님)'), findsOneWidget);
  });

  test('전화번호로 아이디 찾기 및 비밀번호 재설정 정상 동작 테스트', () async {
    final state = AppState(authRepository: MockAuthRepository());

    // 1. 등록된 전화번호로 아이디 찾기 시 가입된 아이디가 정상 반환됨
    final found = await state.findUsernameByPhone('01012345678');
    expect(found, 'demo_user');

    // 하이픈(-) 포함 번호도 동일하게 정규화되어 조회됨
    final foundWithDash = await state.findUsernameByPhone('010-1234-5678');
    expect(foundWithDash, 'demo_user');

    // 2. 미등록 전화번호로 조회 시 null 반환
    final notFound = await state.findUsernameByPhone('01099999999');
    expect(notFound, isNull);

    // 3. 신규 가입 후 해당 번호로 아이디 조회가 정상 동작함
    await state.signUpWithIdPassword(
      username: 'pubg_pro_gamer',
      password: 'password1234',
      phoneNumber: '01055556666',
      name: '프로게이머',
    );
    final newlyFound = await state.findUsernameByPhone('01055556666');
    expect(newlyFound, 'pubg_pro_gamer');

    // 4. 비밀번호 재설정 테스트: 올바른 아이디/전화번호로 재설정 성공
    final resetSuccess = await state.resetPasswordByPhone(
      username: 'pubg_pro_gamer',
      phoneNumber: '01055556666',
      newPassword: 'newPassword5678!',
    );
    expect(resetSuccess, isTrue);

    // 잘못된 아이디로 재설정 시 실패
    final resetFail = await state.resetPasswordByPhone(
      username: 'wrong_username',
      phoneNumber: '01055556666',
      newPassword: 'newPassword5678!',
    );
    expect(resetFail, isFalse);
  });

  testWidgets('온보딩 화면에서 아이디 / 비밀번호 찾기 모드로 전환 및 UI 정상 표시 테스트', (tester) async {
    final state = AppState(authRepository: MockAuthRepository());
    await tester.pumpWidget(PlayCashApp(state: state));

    // 로그인 화면 확인
    expect(find.text('PlayCash 로그인'), findsOneWidget);
    expect(find.text('아이디 / 비밀번호 찾기'), findsOneWidget);

    // '아이디 / 비밀번호 찾기' 탭 클릭
    await tester.tap(find.text('아이디 / 비밀번호 찾기'));
    await tester.pumpAndSettle();

    // 찾기 화면 진입 확인
    expect(find.text('아이디 / 비밀번호 찾기'), findsWidgets);
    expect(find.text('전화번호 본인 인증'), findsOneWidget);
    expect(find.text('가입 휴대폰 번호'), findsOneWidget);
    expect(find.text('인증번호 발송'), findsOneWidget);

    // 가입된 전화번호 입력
    await tester.enterText(find.widgetWithText(TextField, '가입 휴대폰 번호'), '01012345678');
    await tester.tap(find.text('인증번호 발송'));
    await tester.pumpAndSettle();

    // 인증번호 입력창 및 타이머 노출 확인
    expect(find.text('인증번호 6자리'), findsOneWidget);
    expect(find.text('인증하기'), findsOneWidget);

    // 인증번호 입력 및 인증하기 탭
    await tester.enterText(find.widgetWithText(TextField, '인증번호 6자리'), '123456');
    await tester.tap(find.text('인증하기'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    // 아이디 확인 카드 및 비밀번호 재설정 카드 노출 확인
    expect(find.text('가입된 아이디 확인'), findsOneWidget);
    expect(find.text('demo_user'), findsOneWidget);
    expect(find.text('비밀번호 재설정'), findsOneWidget);
    expect(find.text('새 비밀번호 (6자 이상)'), findsOneWidget);
    expect(find.text('새 비밀번호 확인'), findsOneWidget);
    expect(find.text('비밀번호 변경 완료'), findsOneWidget);

    // 새 비밀번호 입력 및 비밀번호 변경 완료
    await tester.enterText(find.widgetWithText(TextField, '새 비밀번호 (6자 이상)'), 'newPassword123');
    await tester.enterText(find.widgetWithText(TextField, '새 비밀번호 확인'), 'newPassword123');
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.tap(find.text('비밀번호 변경 완료'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    // 비밀번호 재설정 완료 후 로그인 화면으로 자동 복귀 및 아이디 자동 채움 확인
    expect(find.text('PlayCash 로그인'), findsOneWidget);
    expect(find.text('demo_user'), findsOneWidget);
  });

  testWidgets('기본 화이트 모드로 시작하고 내 정보 설정에서 다크 모드로 전환·유지된다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState(authRepository: MockAuthRepository());
    state.debugSkipOnboarding();

    expect(state.isDarkMode, isFalse);
    expect(AppColors.isDark, isFalse);

    await tester.pumpWidget(PlayCashApp(state: state));
    await tester.pumpAndSettle();

    // 기본 테마가 밝은 화이트 모드인지 확인
    final lightApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(lightApp.theme?.brightness, Brightness.light);

    // 내 정보(프로필) 탭으로 이동해 다크 모드 스위치 확인 및 토글
    await tester.tap(find.text('내 정보'));
    await tester.pumpAndSettle();
    expect(find.text('앱 설정'), findsOneWidget);
    expect(find.text('다크 모드'), findsOneWidget);

    await tester.tap(find.widgetWithText(SwitchListTile, '다크 모드'));
    await tester.pumpAndSettle();

    expect(state.isDarkMode, isTrue);
    expect(AppColors.isDark, isTrue);
    final darkApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(darkApp.theme?.brightness, Brightness.dark);

    // 다시 화이트 모드로 원복
    await tester.tap(find.widgetWithText(SwitchListTile, '다크 모드'));
    await tester.pumpAndSettle();
    expect(state.isDarkMode, isFalse);
    expect(AppColors.isDark, isFalse);
  });

  testWidgets('배그 보급상자 커스텀 아이콘(SupplyCrateIcon)이 홈 화면 및 낙하산·비활성 상태에서 정상 렌더링된다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState(authRepository: MockAuthRepository());
    state.debugSkipOnboarding();
    state.debugAddBoxes(2);

    await tester.pumpWidget(PlayCashApp(state: state));
    await tester.pumpAndSettle();

    expect(find.byType(SupplyCrateIcon), findsWidgets);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              SupplyCrateIcon(size: 64),
              SupplyCrateIcon(size: 110, parachute: true),
              SupplyCrateIcon(size: 48, enabled: false),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(SupplyCrateIcon), findsNWidgets(3));
  });

  testWidgets('매치 상세 바텀시트 하단 확인 버튼이 모바일 시스템 네비게이션 바(48px) 위에 배치된다', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 2.0; // 논리 크기 400 x 800
    tester.view.viewPadding = const FakeViewPadding(bottom: 96); // 논리 하단 바 48px
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.view.resetViewPadding();
    });

    final state = AppState();
    state.matches.clear();
    state.matches.add(
      MatchRecord.fromMap({
        'matchId': 'm_nav_safe',
        'mapName': 'Baltic_Main',
        'gameMode': 'squad',
        'winPlace': 3,
        'kills': 4,
        'damage': 420,
        'timeSurvivedSec': 1200,
        'isPreSignup': true,
        'playedAt': DateTime(2026, 12, 1, 18, 0).toIso8601String(),
      }),
    );

    await tester.pumpWidget(
      AppScope(
        state: state,
        child: const MaterialApp(home: MatchesScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('가입 전 매치'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('가입 전 매치'));
    await tester.pumpAndSettle();

    final confirmBtn = find.widgetWithText(FilledButton, '확인');
    expect(confirmBtn, findsOneWidget);

    final rect = tester.getRect(confirmBtn);
    // 화면 논리 높이 800px - 하단 네비게이션 바 48px = 752px 위쪽에 버튼 하단이 위치해야 함
    expect(rect.bottom, lessThanOrEqualTo(800 - 48));
  });
}
