/// The words of every status, kept together: the only place they are
/// written (rule B7). The app's `status.dart` pairs each with its colour,
/// glyph and spoken label; plain Dart, so models and modules use the
/// words too.
library;

/// The words of the statuses.
abstract final class StatusWords {
  static const notBilled = '未出帳';
  static const billed = '已出帳';
  static const dueTodayCard = '今天繳款';
  static const overdue = '已逾期';

  /// An entry dated after today, not counted until its day (D25).
  static const planned = '預定';

  /// Before the days left to pay a card bill: 還有 3 天.
  static const daysLeft = '還有';
  static const paid = '已繳清';
  static const left = '剩';
  static const near = '快用完';
  static const over = '超支';
  static const held = '持有中';
  static const soldOut = '已賣光';
  static const upcoming = '未到期';
  static const due = '到期';
  static const booked = '已入帳';
  static const skipped = '已略過';
  static const paused = '已暫停';

  /// A savings goal against its plan: as much saved as planned by now, or
  /// less; its month over; no month in mind; come to; ended.
  static const onTrack = '跟得上';
  static const behind = '落後';
  static const pastDue = '過了期限';
  static const openEnded = '不設期限';
  static const reached = '已存到';
  static const ended = '已結束';
}
