/// How a period of a recurring item is shown: its words, colour and
/// glyph (rule B7: the words are the design system's [StatusWords]).
/// Whether a state holds is decided by [recurringPeriodStatus].
library;

import 'package:design/glyphs.dart';
import 'package:design/status_look.dart';
import 'package:design/theme.dart';
import 'package:design/words/status_words.dart';

import '../calc/period_status.dart';

/// One period of a recurring item on screen.
StatusLook recurringLook(RecurringPeriodStatus status) => switch (status) {
  RecurringPeriodStatus.upcoming => const StatusLook(
    id: 'upcoming',
    words: StatusWords.upcoming,
    color: AppColors.muted,
    glyph: Glyph.calendar,
  ),
  RecurringPeriodStatus.due => const StatusLook(
    id: 'due',
    words: StatusWords.due,
    color: AppColors.accent,
    glyph: Glyph.bell,
  ),
  RecurringPeriodStatus.booked => const StatusLook(
    id: 'booked',
    words: StatusWords.booked,
    color: AppColors.positive,
    glyph: Glyph.check,
  ),
  RecurringPeriodStatus.skipped => const StatusLook(
    id: 'skipped',
    words: StatusWords.skipped,
    color: AppColors.faint,
    glyph: Glyph.next,
  ),
  RecurringPeriodStatus.paused => const StatusLook(
    id: 'paused',
    words: StatusWords.paused,
    color: AppColors.faint,
    glyph: Glyph.hourglass,
  ),
};
