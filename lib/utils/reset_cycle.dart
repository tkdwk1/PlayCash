import '../config/economy.dart';

/// 일일 / 주간 초기화 주기 계산 (KST 기준, 기기 시간대와 무관)
///
/// - 일일 주기: 매일 [Economy.dailyResetHour]시(06:00) ~ 다음 날 06:00
/// - 주간 주기: 매주 [Economy.weeklyResetWeekday] 06:00 ~ 다음 주 같은 요일 06:00
///
/// 반환값은 모두 실제 시점(UTC instant)입니다. 실서비스에서는 서버 시각으로 동일하게 판정합니다.
class ResetCycle {
  ResetCycle._();

  static const Duration _offset = Economy.resetTimeZoneOffset;

  /// KST 벽시계 값을 필드로 갖는 UTC DateTime (계산 전용)
  static DateTime _wall(DateTime now) => now.toUtc().add(_offset);

  /// 현재가 속한 일일 주기의 시작 시점
  static DateTime dailyPeriodStart(DateTime now) =>
      _dailyStartWall(now).subtract(_offset);

  /// 다음 일일 초기화 시점 (일일 미션·일일 한도·출석 초기화)
  static DateTime nextDailyReset(DateTime now) =>
      dailyPeriodStart(now).add(const Duration(days: 1));

  /// 현재가 속한 주간 주기의 시작 시점
  static DateTime weeklyPeriodStart(DateTime now) {
    final dayStart = _dailyStartWall(now);
    final daysBack = (dayStart.weekday - Economy.weeklyResetWeekday + 7) % 7;
    return dayStart.subtract(Duration(days: daysBack)).subtract(_offset);
  }

  /// 다음 주간 초기화 시점
  static DateTime nextWeeklyReset(DateTime now) =>
      weeklyPeriodStart(now).add(const Duration(days: 7));

  static DateTime _dailyStartWall(DateTime now) {
    final w = _wall(now);
    var start = DateTime.utc(w.year, w.month, w.day, Economy.dailyResetHour);
    if (w.isBefore(start)) start = start.subtract(const Duration(days: 1));
    return start;
  }

  /// 남은 시간을 '5시간 12분' / '3일 4시간' 형태로 표시
  static String formatRemaining(Duration d) {
    if (d.isNegative) return '0분';
    if (d.inDays >= 1) return '${d.inDays}일 ${d.inHours % 24}시간';
    if (d.inHours >= 1) return '${d.inHours}시간 ${d.inMinutes % 60}분';
    return '${d.inMinutes.clamp(1, 59)}분';
  }

  static const _weekdayNames = ['월', '화', '수', '목', '금', '토', '일'];

  /// 예: '매일 오전 6시'
  static String get dailyLabel => '매일 오전 ${Economy.dailyResetHour}시';

  /// 예: '매주 수요일 오전 6시'
  static String get weeklyLabel =>
      '매주 ${_weekdayNames[Economy.weeklyResetWeekday - 1]}요일 오전 ${Economy.dailyResetHour}시';
}
