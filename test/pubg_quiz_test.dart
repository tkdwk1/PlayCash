import 'package:flutter_test/flutter_test.dart';
import 'package:playcash/config/economy.dart';
import 'package:playcash/data/pubg_quiz_data.dart';
import 'package:playcash/state/app_state.dart';

void main() {
  group('PubgQuizData 무결성 검증', () {
    test('60문항 모두 고유 ID, 비어있지 않은 질문·해설, O/X 균형 유지', () {
      const list = PubgQuizData.questions;
      expect(list.length, 60);

      final ids = list.map((q) => q.id).toSet();
      expect(ids.length, list.length, reason: '중복된 퀴즈 ID가 있으면 안 됩니다.');

      final oCount = list.where((q) => q.answer).length;
      final xCount = list.where((q) => !q.answer).length;
      expect(oCount, 30);
      expect(xCount, 30);

      for (final q in list) {
        expect(q.category.trim().isNotEmpty, isTrue);
        expect(q.question.trim().isNotEmpty, isTrue);
        expect(q.explanation.trim().isNotEmpty, isTrue);
      }
    });
  });

  group('일일 배그 OX 퀴즈 상태·보상·리셋 검증', () {
    test('하루 기본 1회 + 광고 추가 최대 1회(총 2회), 정답/오답 보상 및 중복 방지', () async {
      var now = DateTime.utc(2026, 6, 1, 1, 0); // 10:00 KST
      final s = AppState(clock: () => now);

      expect(s.canAnswerDailyQuiz, isTrue);
      expect(s.canUnlockExtraQuizWithAd, isFalse);
      expect(s.dailyQuizTotalLimit, 1);

      // 1번째 문제: 정답 제출 → 플레이시간 보상과 동일 범위(1~4P) 지급
      final q1 = s.getActiveQuiz();
      final r1 = await s.submitDailyQuizAsync(q1.answer);
      expect(r1, isNotNull);
      expect(r1!.isCorrect, isTrue);
      expect(
        r1.points,
        inInclusiveRange(Economy.normalBoxMin, Economy.normalBoxMax),
      );
      expect(s.points, r1.points);
      expect(s.canAnswerDailyQuiz, isFalse);
      expect(s.canUnlockExtraQuizWithAd, isTrue);

      // 추가 해금 전 재제출 불가
      expect(await s.submitDailyQuizAsync(true), isNull);

      // 광고 시청으로 1문제 추가 해금
      final unlocked = await s.unlockExtraQuizWithAdAsync();
      expect(unlocked, isTrue);
      expect(s.canAnswerDailyQuiz, isTrue);
      expect(s.canUnlockExtraQuizWithAd, isFalse);
      expect(s.dailyQuizTotalLimit, 2);

      // 2번째 문제는 1번째 문제와 중복되지 않음
      final q2 = s.getActiveQuiz();
      expect(q2.id, isNot(q1.id));

      // 2번째 문제: 오답 제출 → 소량 위로 보상(1P), 열쇠·광고 없음
      final ptsBeforeWrong = s.points;
      final r2 = await s.submitDailyQuizAsync(!q2.answer);
      expect(r2, isNotNull);
      expect(r2!.isCorrect, isFalse);
      expect(r2.points, Economy.quizWrongConsolationPoints);
      expect(r2.goldenDropped, isFalse);
      expect(r2.popupAd, isFalse);
      expect(r2.adOffered, isFalse);
      expect(s.points, ptsBeforeWrong + Economy.quizWrongConsolationPoints);

      // 하루 최대 2회 소진 후 추가 해금 불가
      expect(s.isDailyQuizAllDone, isTrue);
      expect(await s.unlockExtraQuizWithAdAsync(), isFalse);

      // 다음 날 06:00 KST 지나면 자동 리셋
      now = DateTime.utc(2026, 6, 1, 21, 5); // 다음날 06:05 KST
      s.refreshResets();
      expect(s.canAnswerDailyQuiz, isTrue);
      expect(s.effectiveDailyQuizPlayed, 0);
      expect(s.effectiveDailyQuizAdUnlocked, 0);
    });
  });
}
