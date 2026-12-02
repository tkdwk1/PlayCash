import 'package:flutter_test/flutter_test.dart';
import 'package:playcash/services/patch_notes_service.dart';

void main() {
  group('PubgPatchNote 모델 직렬화·표시 검증', () {
    test('JSON 파싱 및 KST 날짜 포맷·소스 라벨이 정확하다', () {
      final note = PubgPatchNote.fromJson({
        'id': 'pubg_11419',
        'title': '패치 노트 - 업데이트 44.2',
        'summary': '업데이트 44.2에서 신규 기능 및 개선 사항을 만나보세요.',
        'url': 'https://pubg.com/ko/news/11419',
        'thumbnailUrl': 'https://wstatic-prod-boc.krafton.com/thumb.jpg',
        'publishedAt': '2026-11-30T15:30:00.000Z', // KST 2026-12-01 00:30
        'source': 'pubg_official_ko',
      });

      expect(note.id, 'pubg_11419');
      expect(note.title, '패치 노트 - 업데이트 44.2');
      expect(note.sourceLabel, 'PUBG 공식');
      expect(note.formattedDate, '2026.12.01');

      final roundTrip = PubgPatchNote.fromJson(note.toJson());
      expect(roundTrip.id, note.id);
      expect(roundTrip.url, note.url);
    });

    test('Steam 폴백 항목은 Steam 공지 라벨을 반환한다', () {
      final note = PubgPatchNote.fromJson({
        'id': 'steam_1234',
        'title': 'Patch Notes - Update 44.2',
        'summary': 'Update summary',
        'url': 'https://store.steampowered.com/news/app/578080',
        'thumbnailUrl': '',
        'publishedAt': DateTime.now().toIso8601String(),
        'source': 'steam_news',
      });

      expect(note.sourceLabel, 'Steam 공지');
      expect(note.isRecent, isTrue);
    });
  });
}
