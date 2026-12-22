import 'package:design/display/amount.dart' show CountUnit, countOf;
import 'package:design/glyphs.dart';
import 'package:design/status_look.dart';
import 'package:design/theme.dart';
import 'package:ledger_entries/model.dart' show Entry, TransferDrafts;

import '../calc/advance.dart';
import '../model/words.dart';

/// How long [oldest], the oldest sum still owed, has waited, in words:
/// 最久 3 天, 今天借出, or 期初就欠 for what was owed from the start, whose
/// day is not known (R136-2); none for a sum dated ahead (R136-6).
String? oldestAge(DateTime today, Entry oldest) {
  final day = TransferDrafts.lentOn(oldest);
  if (day == null) return LoansWords.sinceStart;
  return switch (daysSince(today, day)) {
    null => null,
    0 => LoansWords.lentToday,
    final days => LoansWords.oldest(countOf(days, CountUnit.days)),
  };
}

/// The one lent first of [owed], sums still owed by one person or more;
/// null without any. What was owed from the start came before every
/// other, though no day is known for it (R136-2).
Entry? oldestOwed(Iterable<Entry> owed) {
  Entry? oldest;
  for (final sum in owed) {
    if (TransferDrafts.isOpeningOwed(sum)) return sum;
    if (oldest == null || sum.date.isBefore(oldest.date)) oldest = sum;
  }
  return oldest;
}

/// A sum paid for someone on screen.
StatusLook advanceLook(AdvanceStatus status) => switch (status) {
  AdvanceStatus.open => const StatusLook(
    id: 'open',
    words: AdvanceWords.open,
    color: AppColors.muted,
    glyph: Glyph.hourglass,
  ),
  AdvanceStatus.partlySettled => const StatusLook(
    id: 'partlySettled',
    words: AdvanceWords.partlySettled,
    color: Palette.gold,
    glyph: Glyph.coins,
  ),
  AdvanceStatus.settled => const StatusLook(
    id: 'settled',
    words: AdvanceWords.settled,
    color: AppColors.positive,
    glyph: Glyph.check,
  ),
};
