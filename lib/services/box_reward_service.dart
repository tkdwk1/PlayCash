import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// P1-09: 서버에서 개봉된 상자 결과 모델
class ServerBoxOpenResult {
  const ServerBoxOpenResult({
    required this.points,
    required this.goldenDropped,
    required this.popupAd,
    required this.adOffered,
    this.newPoints,
    this.newBoxes,
    this.newGoldenBoxes,
  });

  final int points;
  final bool goldenDropped;
  final bool popupAd;
  final bool adOffered;
  final int? newPoints;
  final int? newBoxes;
  final int? newGoldenBoxes;

  factory ServerBoxOpenResult.fromJson(Map<String, dynamic> json) {
    return ServerBoxOpenResult(
      points: json['points'] as int? ?? 1,
      goldenDropped: json['goldenDropped'] as bool? ?? false,
      popupAd: json['popupAd'] as bool? ?? false,
      adOffered: json['adOffered'] as bool? ?? false,
      newPoints: json['newPoints'] as int?,
      newBoxes: json['newBoxes'] as int?,
      newGoldenBoxes: json['newGoldenBoxes'] as int?,
    );
  }
}

/// P1-09: 서버 측 상자 개봉, 황금상자, 광고 보너스 및 포인트 원장(Ledger) 통신 서비스
class BoxRewardService {
  BoxRewardService({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
    this.isMock = false,
  })  : _injectedAuth = auth,
        _injectedFirestore = firestore;

  BoxRewardService.mock()
      : _injectedAuth = null,
        _injectedFirestore = null,
        isMock = true;

  final FirebaseAuth? _injectedAuth;
  final FirebaseFirestore? _injectedFirestore;
  final bool isMock;

  FirebaseAuth? get _auth {
    if (isMock) return null;
    if (_injectedAuth != null) return _injectedAuth;
    try {
      return FirebaseAuth.instance;
    } catch (_) {
      return null;
    }
  }

  FirebaseFirestore? get _firestore {
    if (isMock) return null;
    if (_injectedFirestore != null) return _injectedFirestore;
    try {
      return FirebaseFirestore.instance;
    } catch (_) {
      return null;
    }
  }

  static const String _functionsBaseUrl =
      'https://us-central1-playcash-app.cloudfunctions.net';

  /// Firebase Callable Functions 표준 프로토콜 호출
  Future<Map<String, dynamic>?> _callFunction(
    String functionName, [
    Map<String, dynamic>? data,
    Duration timeout = const Duration(seconds: 8),
  ]) async {
    if (isMock) return null;

    final user = _auth?.currentUser;
    if (user == null) {
      debugPrint('[BoxRewardService] Unauthenticated user, skipping server call');
      return null;
    }

    try {
      final token = await user.getIdToken();
      final uri = Uri.parse('$_functionsBaseUrl/$functionName');
      final response = await http
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              if (token != null) 'Authorization': 'Bearer $token',
            },
            body: jsonEncode({'data': data ?? {}}),
          )
          .timeout(timeout);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        // Callable 규격은 { "result": { ... } } 로 감싸져 반환됨
        if (decoded.containsKey('result')) {
          return decoded['result'] as Map<String, dynamic>;
        }
        return decoded;
      } else {
        debugPrint(
            '[BoxRewardService] Function $functionName error HTTP ${response.statusCode}: ${response.body}');
        return null;
      }
    } catch (e) {
      debugPrint('[BoxRewardService] Function $functionName exception: $e');
      return null;
    }
  }

  /// 일반 상자 서버 개봉 (치팅 방지 난수 추첨 및 원장 기록)
  Future<ServerBoxOpenResult?> openBoxOnServer() async {
    if (isMock) return null;
    final res = await _callFunction('openBox');
    if (res != null && res['success'] == true) {
      return ServerBoxOpenResult.fromJson(res);
    }
    return null;
  }

  /// 황금 상자 서버 개봉 (8~22P 추첨 및 원장 기록)
  Future<({int points, int? newPoints})?> openGoldenBoxResultOnServer() async {
    if (isMock) return null;
    final res = await _callFunction('openGoldenBox');
    if (res != null && res['success'] == true) {
      final pts = res['points'] as int?;
      if (pts != null) {
        return (points: pts, newPoints: res['newPoints'] as int?);
      }
    }
    return null;
  }

  /// 황금 상자 서버 개봉 (레거시 int 호환)
  Future<int?> openGoldenBoxOnServer() async {
    final res = await openGoldenBoxResultOnServer();
    return res?.points;
  }

  /// 선택형 보너스 광고 시청 보상 적립 (+8P 확정 및 원장 기록)
  Future<({int pointsAdded, int? newPoints})?> claimAdBonusResultOnServer() async {
    if (isMock) return null;
    final res = await _callFunction('claimAdBonus');
    if (res != null && res['success'] == true) {
      return (
        pointsAdded: res['pointsAdded'] as int? ?? 8,
        newPoints: res['newPoints'] as int?,
      );
    }
    return null;
  }

  /// 선택형 보너스 광고 시청 보상 적립 (레거시 int 호환)
  Future<int?> claimAdBonusOnServer() async {
    final res = await claimAdBonusResultOnServer();
    return res?.pointsAdded;
  }

  /// P1-08: 단건 미션 달성 보상 서버 수령 (상자 지급 및 ledger 기록)
  Future<int?> claimMissionRewardOnServer(
    String missionId,
    String period,
  ) async {
    if (isMock) return null;
    final res = await _callFunction('claimMissionReward', {
      'missionId': missionId,
      'period': period,
    });
    if (res != null && res['success'] == true) {
      return res['rewardBoxes'] as int?;
    }
    return null;
  }

  /// P1-08: 달성 완료된 미션 일괄 서버 수령 (상자 일괄 지급 및 ledger 기록)
  Future<int?> claimAllMissionsOnServer([String? period]) async {
    if (isMock) return null;
    final res = await _callFunction('claimAllMissions', {
      if (period != null) 'period': period,
    });
    if (res != null && res['success'] == true) {
      return res['totalBoxes'] as int?;
    }
    return null;
  }

  /// P1-08: 서버에 저장된 현재 주기 일일/주간 미션 상태 조회
  Future<Map<String, dynamic>?> getUserMissionsOnServer() async {
    if (isMock) return null;
    final res = await _callFunction('getUserMissions');
    return res;
  }

  /// 데모 도구 / 데모 매치 상태를 서버 Firestore와 동기화
  Future<Map<String, dynamic>?> syncDemoActionOnServer(
    String action, [
    Map<String, dynamic>? extra,
  ]) async {
    if (isMock) return null;
    return await _callFunction('syncDemoState', {
      'action': action,
      if (extra != null) ...extra,
    });
  }

  /// 가입 직후 또는 매치 기록 탭 [전적 갱신] 시 실제 PUBG 공식 API에서 최근 매치 전적을 즉시 조회·동기화
  Future<Map<String, dynamic>?> syncPlayerMatchesOnServer({
    String? pubgName,
    String? pubgPlatform,
    bool isInitialLink = false,
    int limit = 12,
  }) async {
    if (isMock) return null;
    return await _callFunction(
      'syncPlayerMatches',
      {
        if (pubgName != null) 'pubgName': pubgName,
        if (pubgPlatform != null) 'pubgPlatform': pubgPlatform,
        'isInitialLink': isInitialLink,
        'limit': limit,
      },
      const Duration(seconds: 20),
    );
  }

  /// P2-12: 서버 Cloud Functions를 통한 유저 계정 및 모든 Firestore 데이터 영구 삭제
  Future<bool> deleteAccountOnServer() async {
    if (isMock) return true;
    final res = await _callFunction('deleteAccount', {});
    return res != null && res['success'] == true;
  }

  /// P3-04: 서버 상품권 교환 신청 (원자적 포인트 홀드 + PENDING 생성)
  Future<Map<String, dynamic>?> requestRedemptionOnServer(String cardId) async {
    if (isMock) return null;
    return await _callFunction(
      'requestRedemption',
      {'cardId': cardId},
      const Duration(seconds: 15),
    );
  }

  /// P3-04: 서버에서 내 상품권 교환 내역 목록 조회
  Future<List<Map<String, dynamic>>?> fetchUserRedemptionsOnServer() async {
    if (isMock) return null;
    final res = await _callFunction(
      'getUserRedemptions',
      {},
      const Duration(seconds: 12),
    );
    if (res == null || res['success'] != true) return null;
    final raw = res['orders'];
    if (raw is! List) return const [];
    return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  /// Firestore `users/{uid}/ledger` 서브컬렉션에서 내 포인트/상자 원장 실시간 이력 조회
  Stream<List<Map<String, dynamic>>> streamUserLedger() {
    if (isMock) return const Stream.empty();

    final uid = _auth?.currentUser?.uid;
    final firestore = _firestore;
    if (uid == null || firestore == null) {
      return const Stream.empty();
    }

    return firestore
        .collection('users')
        .doc(uid)
        .collection('ledger')
        .orderBy('createdAt', descending: true)
        .limit(30)
        .snapshots()
        .map((snap) => snap.docs.map((doc) => doc.data()).toList());
  }
}
