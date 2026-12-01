import 'package:design/glyphs.dart';
import 'package:design/status_look.dart';
import 'package:design/theme.dart';

import '../calc/advance.dart';
import '../model/words.dart';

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
