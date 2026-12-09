import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// P1-13: 어드민 유저 조회 결과 모델
class AdminUserSummary {
  const AdminUserSummary({
    required this.uid,
    this.username,
    this.pubgName,
    this.pubgPlatform = 'steam',
    this.phone,
    this.role = 'user',
    this.currentPoints = 0,
    this.currentBoxes = 0,
    this.currentGoldenBoxes = 0,
    this.ownershipVerified = false,
    this.isBanned = false,
    this.banReason,
    this.bannedAt,
    this.isFlaggedAbuse = false,
    this.abuseScore = 0,
    this.abuseFlags = const [],
    this.estimatedAdRevenueKrw = 0,
    this.totalPointsAwarded = 0,
    this.netMarginKrw = 0,
    this.popupAdsShown = 0,
    this.rewardedAdsCompleted = 0,
    this.bannerAdsShown = 0,
  });

  final String uid;
  final String? username;
  final String? pubgName;
  final String pubgPlatform;
  final String? phone;
  final String role;
  final int currentPoints;
  final int currentBoxes;
  final int currentGoldenBoxes;
  final bool ownershipVerified;
  final bool isBanned;
  final String? banReason;
  final DateTime? bannedAt;
  final bool isFlaggedAbuse;
  final int abuseScore;
  final List<String> abuseFlags;
  final int estimatedAdRevenueKrw;
  final int totalPointsAwarded;
  final int netMarginKrw;
  final int popupAdsShown;
  final int rewardedAdsCompleted;
  final int bannerAdsShown;

  AdminUserSummary copyWith({
    int? currentPoints,
    bool? isBanned,
    String? banReason,
    bool clearBanReason = false,
    DateTime? bannedAt,
    bool clearBannedAt = false,
  }) {
    return AdminUserSummary(
      uid: uid,
      username: username,
      pubgName: pubgName,
      pubgPlatform: pubgPlatform,
      phone: phone,
      role: role,
      currentPoints: currentPoints ?? this.currentPoints,
      currentBoxes: currentBoxes,
      currentGoldenBoxes: currentGoldenBoxes,
      ownershipVerified: ownershipVerified,
      isBanned: isBanned ?? this.isBanned,
      banReason: clearBanReason ? null : (banReason ?? this.banReason),
      bannedAt: clearBannedAt ? null : (bannedAt ?? this.bannedAt),
      isFlaggedAbuse: isFlaggedAbuse,
      abuseScore: abuseScore,
      abuseFlags: abuseFlags,
      estimatedAdRevenueKrw: estimatedAdRevenueKrw,
      totalPointsAwarded: totalPointsAwarded,
      netMarginKrw: netMarginKrw,
      popupAdsShown: popupAdsShown,
      rewardedAdsCompleted: rewardedAdsCompleted,
      bannerAdsShown: bannerAdsShown,
    );
  }

  factory AdminUserSummary.fromJson(Map<String, dynamic> json) {
    final bannedAtStr = json['bannedAt'] as String?;
    final rawFlags = json['abuseFlags'] as List<dynamic>? ?? const [];
    return AdminUserSummary(
      uid: json['uid'] as String? ?? '',
      username: json['username'] as String?,
      pubgName: json['pubgName'] as String?,
      pubgPlatform: json['pubgPlatform'] as String? ?? 'steam',
      phone: json['phone'] as String?,
      role: json['role'] as String? ?? 'user',
      currentPoints: (json['currentPoints'] as num?)?.toInt() ?? 0,
      currentBoxes: (json['currentBoxes'] as num?)?.toInt() ?? 0,
      currentGoldenBoxes: (json['currentGoldenBoxes'] as num?)?.toInt() ?? 0,
      ownershipVerified: json['ownershipVerified'] == true,
      isBanned: json['isBanned'] == true,
      banReason: json['banReason'] as String?,
      bannedAt: bannedAtStr != null ? DateTime.tryParse(bannedAtStr) : null,
      isFlaggedAbuse: json['isFlaggedAbuse'] == true,
      abuseScore: (json['abuseScore'] as num?)?.toInt() ?? 0,
      abuseFlags: rawFlags.map((e) => e.toString()).toList(),
      estimatedAdRevenueKrw:
          (json['estimatedAdRevenueKrw'] as num?)?.toInt() ?? 0,
      totalPointsAwarded: (json['totalPointsAwarded'] as num?)?.toInt() ?? 0,
      netMarginKrw: (json['netMarginKrw'] as num?)?.toInt() ?? 0,
      popupAdsShown: (json['popupAdsShown'] as num?)?.toInt() ?? 0,
      rewardedAdsCompleted:
          (json['rewardedAdsCompleted'] as num?)?.toInt() ?? 0,
      bannerAdsShown: (json['bannerAdsShown'] as num?)?.toInt() ?? 0,
    );
  }
}

/// P3-05: 어드민 상품권 교환 검수 항목 모델
class AdminRedemptionItem {
  const AdminRedemptionItem({
    required this.id,
    required this.uid,
    required this.cardId,
    required this.brand,
    required this.faceValue,
    required this.pricePoints,
    required this.title,
    required this.status,
    this.pin,
    this.rejectReason,
    this.pubgName,
    this.username,
    this.phone,
    this.ownershipVerified = false,
    this.isFlaggedAbuse = false,
    this.abuseScore = 0,
    this.abuseFlags = const [],
    this.createdAt,
    this.reviewedAt,
  });

  final String id;
  final String uid;
  final String cardId;
  final String brand;
  final int faceValue;
  final int pricePoints;
  final String title;
  final String status; // PENDING | ISSUED | REJECTED
  final String? pin;
  final String? rejectReason;
  final String? pubgName;
  final String? username;
  final String? phone;
  final bool ownershipVerified;
  final bool isFlaggedAbuse;
  final int abuseScore;
  final List<String> abuseFlags;
  final DateTime? createdAt;
  final DateTime? reviewedAt;

  bool get isPending => status == 'PENDING';
  bool get isSuspicious => isFlaggedAbuse || abuseScore > 0 || !ownershipVerified;

  factory AdminRedemptionItem.fromJson(Map<String, dynamic> json) {
    final rawFlags = json['abuseFlags'] as List<dynamic>? ?? const [];
    return AdminRedemptionItem(
      id: json['id']?.toString() ?? '',
      uid: json['uid']?.toString() ?? '',
      cardId: json['cardId']?.toString() ?? '',
      brand: json['brand']?.toString() ?? '상품권',
      faceValue: (json['faceValue'] as num?)?.toInt() ?? 0,
      pricePoints: (json['pricePoints'] as num?)?.toInt() ?? 0,
      title: json['title']?.toString() ?? '상품권',
      status: (json['status']?.toString() ?? 'PENDING').toUpperCase(),
      pin: json['pin']?.toString(),
      rejectReason: json['rejectReason']?.toString(),
      pubgName: json['pubgName']?.toString(),
      username: json['username']?.toString(),
      phone: json['phone']?.toString(),
      ownershipVerified: json['ownershipVerified'] == true,
      isFlaggedAbuse: json['isFlaggedAbuse'] == true,
      abuseScore: (json['abuseScore'] as num?)?.toInt() ?? 0,
      abuseFlags: rawFlags.map((e) => e.toString()).toList(),
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? ''),
      reviewedAt: DateTime.tryParse(json['reviewedAt']?.toString() ?? ''),
    );
  }
}

/// P1-13: 어드민 원장(Ledger) 조회 항목
class AdminLedgerItem {
  const AdminLedgerItem({
    required this.id,
    required this.type,
    required this.amount,
    required this.balanceAfter,
    required this.description,
    this.adminUid,
    this.createdAt,
  });

  final String id;
  final String type;
  final int amount;
  final int balanceAfter;
  final String description;
  final String? adminUid;
  final DateTime? createdAt;

  factory AdminLedgerItem.fromJson(Map<String, dynamic> json) {
    final createdStr = json['createdAt'] as String?;
    return AdminLedgerItem(
      id: json['id'] as String? ?? '',
      type: json['type'] as String? ?? 'UNKNOWN',
      amount: (json['amount'] as num?)?.toInt() ?? 0,
      balanceAfter: (json['balanceAfter'] as num?)?.toInt() ?? 0,
      description: json['description'] as String? ?? '',
      adminUid: json['adminUid'] as String?,
      createdAt: createdStr != null ? DateTime.tryParse(createdStr) : null,
    );
  }
}

/// P1-13: 어드민 유저 조회 응답
class AdminLookupResult {
  const AdminLookupResult({
    required this.found,
    this.user,
    this.ledger = const [],
    this.message,
  });

  final bool found;
  final AdminUserSummary? user;
  final List<AdminLedgerItem> ledger;
  final String? message;
}

/// P2-07: 운영자용 최근 N일 이코노미·이벤트 집계 요약 모델
class AdminEconomySummary {
  const AdminEconomySummary({
    required this.days,
    required this.activeUsers,
    required this.boxesEarned,
    required this.boxesOpened,
    required this.goldenBoxesOpened,
    required this.pointsAwarded,
    required this.popupAdsShown,
    required this.rewardedAdsCompleted,
    this.bannerAdsShown = 0,
    required this.estimatedAdRevenueKrw,
    required this.payoutPerUser,
    required this.adRevenuePerUser,
    required this.payoutRatioPct,
  });

  final int days;
  final int activeUsers;
  final int boxesEarned;
  final int boxesOpened;
  final int goldenBoxesOpened;
  final int pointsAwarded;
  final int popupAdsShown;
  final int rewardedAdsCompleted;
  final int bannerAdsShown;
  final int estimatedAdRevenueKrw;
  final double payoutPerUser;
  final double adRevenuePerUser;
  final double payoutRatioPct;

  factory AdminEconomySummary.fromJson(Map<String, dynamic> json) {
    final t = json['totals'] is Map
        ? Map<String, dynamic>.from(json['totals'] as Map)
        : json;
    return AdminEconomySummary(
      days: (json['days'] as num?)?.toInt() ?? 7,
      activeUsers: (t['activeUsers'] as num?)?.toInt() ?? 0,
      boxesEarned: (t['boxesEarned'] as num?)?.toInt() ?? 0,
      boxesOpened: (t['boxesOpened'] as num?)?.toInt() ?? 0,
      goldenBoxesOpened: (t['goldenBoxesOpened'] as num?)?.toInt() ?? 0,
      pointsAwarded: (t['pointsAwarded'] as num?)?.toInt() ?? 0,
      popupAdsShown: (t['popupAdsShown'] as num?)?.toInt() ?? 0,
      rewardedAdsCompleted: (t['rewardedAdsCompleted'] as num?)?.toInt() ?? 0,
      bannerAdsShown: (t['bannerAdsShown'] as num?)?.toInt() ?? 0,
      estimatedAdRevenueKrw: (t['estimatedAdRevenueKrw'] as num?)?.toInt() ?? 0,
      payoutPerUser: (t['payoutPerUser'] as num?)?.toDouble() ?? 0.0,
      adRevenuePerUser: (t['adRevenuePerUser'] as num?)?.toDouble() ?? 0.0,
      payoutRatioPct: (t['payoutRatioPct'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

/// P2-08: 운영자용 클라이언트 오류/크래시 리포트 모델
class AdminErrorReport {
  const AdminErrorReport({
    required this.id,
    required this.uid,
    required this.message,
    required this.platform,
    required this.appVersion,
    required this.fatal,
    this.context = '',
    this.createdAt,
  });

  final String id;
  final String uid;
  final String message;
  final String platform;
  final String appVersion;
  final bool fatal;
  final String context;
  final DateTime? createdAt;

  factory AdminErrorReport.fromJson(Map<String, dynamic> json) {
    final createdStr = json['createdAt'] as String?;
    return AdminErrorReport(
      id: json['id'] as String? ?? '',
      uid: json['uid'] as String? ?? '',
      message: json['message'] as String? ?? '',
      platform: json['platform'] as String? ?? 'unknown',
      appVersion: json['appVersion'] as String? ?? '',
      fatal: json['fatal'] == true,
      context: json['context'] as String? ?? '',
      createdAt: createdStr != null ? DateTime.tryParse(createdStr) : null,
    );
  }
}

/// P1-13: 어드민 API 예외
class AdminServiceException implements Exception {
  const AdminServiceException(this.message, {this.code});

  final String message;
  final String? code;

  @override
  String toString() => message;
}

/// P1-13: 운영자 어드민 최소판 서비스 (유저 조회 · 포인트 수동 조정 · 제재)
class AdminService {
  AdminService({
    FirebaseAuth? auth,
    this.isMock = false,
  }) : _injectedAuth = auth;

  AdminService.mock({AdminUserSummary? initialUser})
      : _injectedAuth = null,
        isMock = true,
        _mockUser = initialUser ??
            const AdminUserSummary(
              uid: 'mock_uid_001',
              username: 'demo_user',
              pubgName: 'TGLTN',
              pubgPlatform: 'steam',
              phone: '01012345678',
              role: 'user',
              currentPoints: 1250,
              currentBoxes: 4,
              currentGoldenBoxes: 1,
              ownershipVerified: true,
              isBanned: false,
              estimatedAdRevenueKrw: 1850,
              totalPointsAwarded: 1200,
              netMarginKrw: 650,
              popupAdsShown: 40,
              rewardedAdsCompleted: 85,
              bannerAdsShown: 120,
            );

  final FirebaseAuth? _injectedAuth;
  final bool isMock;

  AdminUserSummary? _mockUser;
  final List<AdminLedgerItem> _mockLedger = [];

  static const String _functionsBaseUrl =
      'https://us-central1-playcash-app.cloudfunctions.net';

  FirebaseAuth? get _auth {
    if (isMock) return null;
    if (_injectedAuth != null) return _injectedAuth;
    try {
      return FirebaseAuth.instance;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>> _callFunction(
    String functionName,
    Map<String, dynamic> data,
  ) async {
    final user = _auth?.currentUser;
    if (user == null) {
      throw const AdminServiceException(
        '로그인이 필요합니다.',
        code: 'unauthenticated',
      );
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
            body: jsonEncode({'data': data}),
          )
          .timeout(const Duration(seconds: 15));

      final body = response.body.isNotEmpty
          ? jsonDecode(response.body) as Map<String, dynamic>
          : <String, dynamic>{};

      if (response.statusCode == 200) {
        final result = body['result'] ?? body['data'];
        if (result is Map<String, dynamic>) return result;
        return <String, dynamic>{};
      }

      final err = body['error'];
      if (err is Map) {
        final msg = err['message'] as String? ?? '서버 오류가 발생했습니다.';
        final status = err['status'] as String?;
        throw AdminServiceException(msg, code: status);
      }
      throw AdminServiceException(
        '요청 실패 (HTTP ${response.statusCode})',
        code: 'http-${response.statusCode}',
      );
    } on AdminServiceException {
      rethrow;
    } catch (e) {
      debugPrint('[AdminService] $functionName error: $e');
      throw AdminServiceException('네트워크 오류가 발생했습니다: $e');
    }
  }

  /// UID, PUBG 닉네임, 아이디 또는 전화번호로 유저 조회
  Future<AdminLookupResult> lookupUser(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      throw const AdminServiceException('검색어를 입력해주세요.');
    }

    if (isMock) {
      final u = _mockUser;
      if (u != null &&
          (u.uid == trimmed ||
              u.pubgName?.toLowerCase() == trimmed.toLowerCase() ||
              u.username?.toLowerCase() == trimmed.toLowerCase())) {
        return AdminLookupResult(
          found: true,
          user: u,
          ledger: List<AdminLedgerItem>.unmodifiable(_mockLedger),
        );
      }
      return const AdminLookupResult(
        found: false,
        message: '일치하는 유저를 찾을 수 없습니다.',
      );
    }

    final res = await _callFunction('adminLookupUser', {'query': trimmed});
    final found = res['found'] == true;
    if (!found) {
      return AdminLookupResult(
        found: false,
        message: res['message'] as String? ?? '일치하는 유저를 찾을 수 없습니다.',
      );
    }

    final userMap = res['user'] as Map<String, dynamic>? ?? <String, dynamic>{};
    final rawLedger = res['ledger'] as List<dynamic>? ?? const [];
    final ledger = rawLedger
        .whereType<Map>()
        .map((e) => AdminLedgerItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();

    return AdminLookupResult(
      found: true,
      user: AdminUserSummary.fromJson(userMap),
      ledger: ledger,
    );
  }

  /// 포인트 수동 지급 / 차감 (서버 원장 감사 로그 기록)
  Future<int> adjustPoints({
    required String targetUid,
    required int delta,
    required String reason,
  }) async {
    if (delta == 0) {
      throw const AdminServiceException('조정 포인트는 0이 될 수 없습니다.');
    }
    if (reason.trim().length < 2) {
      throw const AdminServiceException('조정 사유를 2자 이상 입력해주세요.');
    }

    if (isMock) {
      final u = _mockUser;
      if (u == null || u.uid != targetUid) {
        throw const AdminServiceException('대상 유저를 찾을 수 없습니다.');
      }
      final next = (u.currentPoints + delta).clamp(0, 1 << 30);
      final actualDelta = next - u.currentPoints;
      _mockUser = u.copyWith(currentPoints: next);
      _mockLedger.insert(
        0,
        AdminLedgerItem(
          id: 'mock_${_mockLedger.length + 1}',
          type: 'ADMIN_ADJUST',
          amount: actualDelta,
          balanceAfter: next,
          description: '[운영자 조정] ${reason.trim()}',
          adminUid: 'mock_admin',
          createdAt: DateTime.now(),
        ),
      );
      return next;
    }

    final res = await _callFunction('adminAdjustPoints', {
      'targetUid': targetUid,
      'delta': delta,
      'reason': reason.trim(),
    });
    return (res['newPoints'] as num?)?.toInt() ?? 0;
  }

  /// 유저 제재 / 제재 해제
  Future<void> setUserBan({
    required String targetUid,
    required bool isBanned,
    required String reason,
  }) async {
    if (isBanned && reason.trim().length < 2) {
      throw const AdminServiceException('제재 사유를 2자 이상 입력해주세요.');
    }

    if (isMock) {
      final u = _mockUser;
      if (u == null || u.uid != targetUid) {
        throw const AdminServiceException('대상 유저를 찾을 수 없습니다.');
      }
      _mockUser = u.copyWith(
        isBanned: isBanned,
        banReason: isBanned ? reason.trim() : null,
        clearBanReason: !isBanned,
        bannedAt: isBanned ? DateTime.now() : null,
        clearBannedAt: !isBanned,
      );
      _mockLedger.insert(
        0,
        AdminLedgerItem(
          id: 'mock_${_mockLedger.length + 1}',
          type: isBanned ? 'ADMIN_BAN' : 'ADMIN_UNBAN',
          amount: 0,
          balanceAfter: u.currentPoints,
          description: isBanned
              ? '[운영자 제재] ${reason.trim()}'
              : '[운영자 제재 해제] ${reason.trim().isEmpty ? "해제 처리" : reason.trim()}',
          adminUid: 'mock_admin',
          createdAt: DateTime.now(),
        ),
      );
      return;
    }

    await _callFunction('adminSetUserBan', {
      'targetUid': targetUid,
      'isBanned': isBanned,
      'reason': reason.trim(),
    });
  }

  /// P2-07: 최근 N일 이코노미·이벤트 집계 요약 조회 (지급액 vs 추정 광고수익)
  Future<AdminEconomySummary> getEconomySummary({int days = 7}) async {
    if (isMock) {
      return AdminEconomySummary(
        days: days,
        activeUsers: 12,
        boxesEarned: 84,
        boxesOpened: 68,
        goldenBoxesOpened: 5,
        pointsAwarded: 420,
        popupAdsShown: 24,
        rewardedAdsCompleted: 36,
        bannerAdsShown: 40,
        estimatedAdRevenueKrw: 860,
        payoutPerUser: 35.0,
        adRevenuePerUser: 70.0,
        payoutRatioPct: 50.0,
      );
    }

    final res = await _callFunction('adminGetEconomySummary', {'days': days});
    return AdminEconomySummary.fromJson(res);
  }

  /// P2-09: 어뷰징 의심 계정 목록 조회
  Future<List<AdminUserSummary>> listFlaggedUsers({int limit = 15}) async {
    if (isMock) {
      return const [
        AdminUserSummary(
          uid: 'mock_flagged_001',
          username: 'afk_farmer',
          pubgName: 'AFK_Bot_99',
          pubgPlatform: 'steam',
          currentPoints: 340,
          ownershipVerified: true,
          isFlaggedAbuse: true,
          abuseScore: 45,
          abuseFlags: ['SUICIDE_ZERO_ACTIVITY', 'RAPID_REPEAT_MATCHES'],
        ),
      ];
    }

    final res = await _callFunction('adminListFlaggedUsers', {'limit': limit});
    final raw = res['users'] as List<dynamic>? ?? const [];
    return raw
        .whereType<Map>()
        .map((e) => AdminUserSummary.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// P2-08: 최근 클라이언트 오류/크래시 리포트 조회
  Future<List<AdminErrorReport>> listErrorReports({int limit = 10}) async {
    if (isMock) {
      return [
        AdminErrorReport(
          id: 'err_mock_1',
          uid: 'mock_uid_001',
          message: 'SocketException: PUBG API timeout',
          platform: 'iOS',
          appVersion: '0.1.0',
          fatal: false,
          context: 'refreshPubgMatches',
          createdAt: DateTime.now().subtract(const Duration(minutes: 12)),
        ),
      ];
    }

    final res = await _callFunction('adminListErrorReports', {'limit': limit});
    final raw = res['reports'] as List<dynamic>? ?? const [];
    return raw
        .whereType<Map>()
        .map((e) => AdminErrorReport.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// P3-05: 상품권 교환 신청 목록 조회
  Future<({List<AdminRedemptionItem> items, int pendingCount})> listRedemptions({
    String status = 'PENDING',
    int limit = 50,
  }) async {
    if (isMock) {
      final mockList = [
        AdminRedemptionItem(
          id: 'ord_mock_1',
          uid: 'mock_uid_001',
          cardId: 'cul-5k',
          brand: '문화상품권',
          faceValue: 5000,
          pricePoints: 5000,
          title: '문화상품권 5,000원',
          status: 'PENDING',
          pubgName: 'Chicken_Hunter',
          username: 'hunter01',
          ownershipVerified: true,
          createdAt: DateTime.now().subtract(const Duration(minutes: 15)),
        ),
        AdminRedemptionItem(
          id: 'ord_mock_2',
          uid: 'mock_flagged_001',
          cardId: 'gp-5k',
          brand: '구글플레이 기프트코드',
          faceValue: 5000,
          pricePoints: 5000,
          title: '구글플레이 기프트코드 5,000원',
          status: 'PENDING',
          pubgName: 'AFK_Bot_99',
          username: 'afk_farmer',
          ownershipVerified: true,
          isFlaggedAbuse: true,
          abuseScore: 45,
          abuseFlags: const ['SUICIDE_ZERO_ACTIVITY'],
          createdAt: DateTime.now().subtract(const Duration(minutes: 40)),
        ),
      ];
      final filtered = status == 'ALL'
          ? mockList
          : mockList.where((e) => e.status == status).toList();
      return (
        items: filtered,
        pendingCount: mockList.where((e) => e.isPending).length,
      );
    }

    final res = await _callFunction('adminListRedemptions', {
      'status': status,
      'limit': limit,
    });
    final raw = res['redemptions'] as List<dynamic>? ?? const [];
    final items = raw
        .whereType<Map>()
        .map((e) => AdminRedemptionItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    final pendingCount = (res['pendingCount'] as num?)?.toInt() ?? 0;
    return (items: items, pendingCount: pendingCount);
  }

  /// P3-05: 어드민 단건 승인(PIN 발급) 또는 반려(포인트 환불)
  Future<int> reviewRedemption({
    required String orderId,
    required String decision, // APPROVE | REJECT
    String? pin,
    String? reason,
  }) async {
    if (isMock) return 1;
    final res = await _callFunction('adminReviewRedemption', {
      'orderId': orderId,
      'decision': decision,
      if (pin != null && pin.trim().isNotEmpty) 'pin': pin.trim(),
      if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
    });
    final processed = res['processed'] as List<dynamic>? ?? const [];
    return processed.length;
  }

  /// P3-05: 어드민 정상 건 일괄 승인
  Future<int> batchApproveRedemptions(List<String> orderIds) async {
    if (orderIds.isEmpty) return 0;
    if (isMock) return orderIds.length;
    final res = await _callFunction('adminReviewRedemption', {
      'orderIds': orderIds,
      'decision': 'APPROVE',
    });
    final processed = res['processed'] as List<dynamic>? ?? const [];
    return processed.length;
  }
}
