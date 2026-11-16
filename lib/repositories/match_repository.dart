import '../models/models.dart';

/// P1-03 / P1-06 / P1-07 매치 및 게임 데이터 레포지토리 인터페이스
abstract class MatchRepository {
  /// 최근 감지된 매치 기록 목록 조회
  Future<List<MatchRecord>> getRecentMatches();

  /// 2단계 첫 매치 하이브리드 검증 상태 확인 (P1-06)
  Future<bool> checkVerificationStatus(String pubgNickname);

  /// 백엔드 폴링 워커를 통한 신규 매치 동기화 트리거
  Future<List<MatchRecord>> syncNewMatches();
}

/// 오프라인 프로토타입용 목업 매치 레포지토리
class MockMatchRepository implements MatchRepository {
  final List<MatchRecord> _matches = [
    MatchRecord(
      id: 'm-demo-1',
      map: '에란겔 (Erangel)',
      mode: '스쿼드',
      rank: 1,
      totalTeams: 26,
      kills: 5,
      damage: 642,
      survived: const Duration(minutes: 27, seconds: 12),
      playedAt: DateTime.now().subtract(const Duration(minutes: 45)),
      boxesAwarded: 5,
      partyVerified: true,
    ),
    MatchRecord(
      id: 'm-demo-2',
      map: '미라마 (Miramar)',
      mode: '듀오',
      rank: 4,
      totalTeams: 48,
      kills: 3,
      damage: 388,
      survived: const Duration(minutes: 19, seconds: 40),
      playedAt: DateTime.now().subtract(const Duration(hours: 2, minutes: 10)),
      boxesAwarded: 3,
      partyVerified: false,
    ),
  ];

  @override
  Future<List<MatchRecord>> getRecentMatches() async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
    return List.unmodifiable(_matches);
  }

  @override
  Future<bool> checkVerificationStatus(String pubgNickname) async {
    await Future<void>.delayed(const Duration(milliseconds: 500));
    return true;
  }

  @override
  Future<List<MatchRecord>> syncNewMatches() async {
    await Future<void>.delayed(const Duration(milliseconds: 700));
    return List.unmodifiable(_matches);
  }
}
