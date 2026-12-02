import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// PUBG 공식 패치노트 항목 모델
class PubgPatchNote {
  const PubgPatchNote({
    required this.id,
    required this.title,
    required this.summary,
    required this.url,
    required this.thumbnailUrl,
    required this.publishedAt,
    required this.source,
  });

  final String id;
  final String title;
  final String summary;
  final String url;
  final String thumbnailUrl;
  final DateTime publishedAt;
  final String source;

  /// 최근 14일 이내 게시된 패치노트 여부
  bool get isRecent => DateTime.now().difference(publishedAt).inDays <= 14;

  String get sourceLabel =>
      source == 'pubg_official_ko' ? 'PUBG 공식' : 'Steam 공지';

  String get formattedDate {
    final kst = publishedAt.toUtc().add(const Duration(hours: 9));
    final y = kst.year;
    final m = kst.month.toString().padLeft(2, '0');
    final d = kst.day.toString().padLeft(2, '0');
    return '$y.$m.$d';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'summary': summary,
        'url': url,
        'thumbnailUrl': thumbnailUrl,
        'publishedAt': publishedAt.toIso8601String(),
        'source': source,
      };

  factory PubgPatchNote.fromJson(Map<String, dynamic> json) {
    final parsedDate = DateTime.tryParse(json['publishedAt']?.toString() ?? '') ??
        DateTime.now();
    return PubgPatchNote(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? 'PUBG 패치노트',
      summary: json['summary']?.toString() ?? '',
      url: json['url']?.toString() ??
          'https://pubg.com/ko/news?category=patch_notes',
      thumbnailUrl: json['thumbnailUrl']?.toString() ?? '',
      publishedAt: parsedDate,
      source: json['source']?.toString() ?? 'pubg_official_ko',
    );
  }
}

/// Cloud Functions(`getPubgPatchNotes`) + 로컬 SharedPreferences 캐시 연동 서비스
class PatchNotesService {
  PatchNotesService._();

  static const String _endpoint =
      'https://us-central1-playcash-app.cloudfunctions.net/getPubgPatchNotes';
  static const String _prefCacheKey = 'playcash_pubg_patch_notes_cache_v1';

  static List<PubgPatchNote>? _memoryCache;

  /// 메모리 또는 로컬 캐시에 저장된 패치노트를 즉시 반환 (홈 화면 0ms 렌더링용)
  static Future<List<PubgPatchNote>> loadCached() async {
    if (_memoryCache != null && _memoryCache!.isNotEmpty) {
      return _memoryCache!;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefCacheKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          final list = decoded
              .whereType<Map>()
              .map((e) => PubgPatchNote.fromJson(Map<String, dynamic>.from(e)))
              .toList();
          if (list.isNotEmpty) {
            _memoryCache = list;
            return list;
          }
        }
      }
    } catch (_) {}
    return const [];
  }

  /// 서버(`getPubgPatchNotes`)에서 최신 배그 패치노트 목록을 가져오고 로컬 캐시에 갱신
  static Future<List<PubgPatchNote>> fetchLatest({
    bool forceRefresh = false,
  }) async {
    try {
      String? idToken;
      try {
        idToken = await FirebaseAuth.instance.currentUser?.getIdToken();
      } catch (_) {}

      final headers = <String, String>{
        'Content-Type': 'application/json',
        if (idToken != null && idToken.isNotEmpty)
          'Authorization': 'Bearer $idToken',
      };

      final res = await http
          .post(
            Uri.parse(_endpoint),
            headers: headers,
            body: jsonEncode({
              'data': {'forceRefresh': forceRefresh},
            }),
          )
          .timeout(const Duration(seconds: 12));

      if (res.statusCode == 200) {
        final body = jsonDecode(res.body);
        final payload = body is Map ? (body['result'] ?? body['data'] ?? body) : null;
        final rawItems = payload is Map ? payload['items'] : null;
        if (rawItems is List) {
          final list = rawItems
              .whereType<Map>()
              .map((e) => PubgPatchNote.fromJson(Map<String, dynamic>.from(e)))
              .where((e) => e.title.isNotEmpty)
              .toList();
          if (list.isNotEmpty) {
            _memoryCache = list;
            try {
              final prefs = await SharedPreferences.getInstance();
              await prefs.setString(
                _prefCacheKey,
                jsonEncode(list.map((e) => e.toJson()).toList()),
              );
            } catch (_) {}
            return list;
          }
        }
      }
    } catch (e) {
      debugPrint('[PatchNotesService] fetchLatest notice: $e');
    }

    return loadCached();
  }
}
