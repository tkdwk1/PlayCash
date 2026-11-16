import '../models/models.dart';

/// P1-03 / P1-04 / P1-05 인증 및 계정 관리 레포지토리 인터페이스
abstract class AuthRepository {
  /// 현재 로그인된 사용자 정보 (없으면 null)
  PlayerStats? get currentUser;

  /// 휴대폰 SMS 인증번호 발송 (P1-04)
  Future<void> sendVerificationCode(String phoneNumber);

  /// 휴대폰 SMS 인증번호 확인 및 1인 1계정 등록 (P1-04)
  Future<bool> verifyPhoneCode({
    required String name,
    required String phoneNumber,
    required String smsCode,
  });

  /// Steam OpenID 2.0 웹뷰 로그인 및 고유 SteamID64 연동 (P1-05)
  Future<String> linkSteamAccount();

  /// PUBG 닉네임 입력 및 1단계 즉시 소유 검증 (P1-06)
  Future<bool> linkPubgAccount({
    required String steamId,
    required String pubgNickname,
  });

  /// 회원 탈퇴 (스토어 필수 정책 P2-12)
  Future<void> deleteAccount();
}

/// 오프라인 프로토타입용 목업 인증 레포지토리
class MockAuthRepository implements AuthRepository {
  PlayerStats? _user;

  @override
  PlayerStats? get currentUser => _user;

  @override
  Future<void> sendVerificationCode(String phoneNumber) async {
    await Future<void>.delayed(const Duration(milliseconds: 600));
  }

  @override
  Future<bool> verifyPhoneCode({
    required String name,
    required String phoneNumber,
    required String smsCode,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 800));
    _user = PlayerStats(
      nickname: 'Chicken_Master',
      tier: '플래티넘 2',
      kda: 2.84,
      avgDamage: 345,
      avgRank: 8.2,
      mainRole: '오더 · 돌격',
      top10Rate: 46.5,
    );
    return true;
  }

  @override
  Future<String> linkSteamAccount() async {
    await Future<void>.delayed(const Duration(milliseconds: 900));
    return '76561198000000001';
  }

  @override
  Future<bool> linkPubgAccount({
    required String steamId,
    required String pubgNickname,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 1000));
    return true;
  }

  @override
  Future<void> deleteAccount() async {
    await Future<void>.delayed(const Duration(milliseconds: 500));
    _user = null;
  }
}
