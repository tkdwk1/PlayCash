import '../data/mock_data.dart';
import '../models/models.dart';

/// P1-03 / P4-07 실시간 파티 매칭 레포지토리 인터페이스
abstract class PartyRepository {
  /// 모집 중인 파티 목록 조회
  Future<List<PartyPost>> getParties({
    PubgPlatform platform = PubgPlatform.steam,
    String mode = '전체',
    Set<String>? tags,
  });

  /// 새 파티 모집 등록
  Future<PartyPost> createParty({
    required PlayerStats leader,
    required String mode,
    required List<String> tags,
    required String memo,
    PubgPlatform platform = PubgPlatform.steam,
  });

  /// 파티 참가 요청 전송
  Future<void> requestJoinParty(String partyId, PlayerStats applicant);

  /// 파티 참가 요청 수락 / 거절
  Future<void> respondJoinRequest({
    required String partyId,
    required PlayerStats applicant,
    required bool accept,
  });

  /// 파티 탈퇴 또는 해산
  Future<void> leaveParty(String partyId);
}

/// 오프라인 프로토타입용 목업 파티 레포지토리
class MockPartyRepository implements PartyRepository {
  final List<PartyPost> _parties = MockData.parties();

  @override
  Future<List<PartyPost>> getParties({
    PubgPlatform platform = PubgPlatform.steam,
    String mode = '전체',
    Set<String>? tags,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    return _parties.where((p) {
      if (p.platform != platform) return false;
      if (p.isFull) return false;
      if (mode != '전체' && p.mode != mode) return false;
      if (tags != null && tags.isNotEmpty && !p.tags.any(tags.contains)) {
        return false;
      }
      return true;
    }).toList();
  }

  @override
  Future<PartyPost> createParty({
    required PlayerStats leader,
    required String mode,
    required List<String> tags,
    required String memo,
    PubgPlatform platform = PubgPlatform.steam,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
    final post = PartyPost(
      id: 'party-${DateTime.now().millisecondsSinceEpoch}',
      leader: leader,
      mode: mode,
      maxMembers: mode == '듀오' ? 2 : 4,
      currentMembers: 1,
      tags: tags,
      memo: memo,
      createdAt: DateTime.now(),
      platform: platform,
      isMine: true,
      members: [leader],
    );
    _parties.insert(0, post);
    return post;
  }

  @override
  Future<void> requestJoinParty(String partyId, PlayerStats applicant) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final post = _parties.firstWhere((p) => p.id == partyId);
    post.requested = true;
  }

  @override
  Future<void> respondJoinRequest({
    required String partyId,
    required PlayerStats applicant,
    required bool accept,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final post = _parties.firstWhere((p) => p.id == partyId);
    if (accept && !post.isFull) {
      post.currentMembers++;
      if (!post.members.contains(applicant)) {
        post.members.add(applicant);
      }
    }
  }

  @override
  Future<void> leaveParty(String partyId) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    _parties.removeWhere((p) => p.id == partyId && p.isMine);
  }
}
