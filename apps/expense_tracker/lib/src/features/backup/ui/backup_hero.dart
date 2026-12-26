import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/display/date.dart';
import 'package:design/glyphs.dart';
import 'package:design/settings_colors.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../../../core/messages/backup_messages.dart';
import '../../../core/time/app_clock.dart';

/// When a backup was made, as 備份與還原 says it.
String backedUpWhen(DateTime at) =>
    formatWhen(at.toLocal(), today: AppClock.today());

/// 上次備份 and when, on a card in the interface colour; gold with
/// [label] when no automatic backup is on.
class BackupHero extends StatelessWidget {
  const BackupHero({
    super.key,
    required this.at,
    required this.on,
    this.label,
    this.trailing,
    this.onTap,
    this.stale = false,
  });

  final DateTime? at;

  /// Whether any automatic backup is on.
  final bool on;

  /// Said in place of the time, such as 沒有自動備份.
  final String? label;

  /// Under the time, such as the two ways that are on.
  final Widget? trailing;
  final VoidCallback? onTap;

  /// No backup for more than three days: gold.
  final bool stale;

  @override
  Widget build(BuildContext context) {
    final warn = !on || stale;
    final color = warn ? SettingsColors.warning : SettingsColors.backup;
    final at = this.at;
    final now = AppClock.now();
    final days = at == null ? null : now.difference(at.toLocal()).inDays;
    // Noted after the phone's clock (COR-02): stale, but how long ago is
    // not known, so no count of days (review 159, R159-10).
    final ahead = at != null && at.isAfter(now);
    final small = !on
        ? (at == null ? BackupWords.none : BackupWords.lastAt(backedUpWhen(at)))
        : stale && days != null
        ? BackupWords.lastAt(backedUpWhen(at!))
        : BackupWords.lastBackup;
    final big =
        label ??
        (at == null
            ? BackupWords.none
            : stale && ahead
            ? BackupWords.checkClock
            : stale && days != null
            ? BackupWords.daysWithout(countOf(days, CountUnit.days))
            : backedUpWhen(at));
    return ColorCard(
      color: color,
      amount: 0.22,
      onTap: onTap,
      label: BackupWords.heroLabel(small, big),
      padding: const EdgeInsets.fromLTRB(
        Space.s4,
        Space.s3,
        Space.s4,
        Space.s3,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SquareIcon(Glyph.safe, color, size: IconTile.large),
              const SizedBox(width: Space.s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    OneLine(
                      small,
                      style: TextStyle(
                        fontSize: TextSize.small,
                        fontWeight: FontWeight.w700,
                        color: deepOf(color),
                      ),
                    ),
                    OneLine(
                      big,
                      // Whole on a small phone at 130% too: 沒有自… says
                      // nothing.
                      least: FigureScale.least,
                      style: const TextStyle(
                        fontSize: TextSize.figure,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              if (onTap != null)
                const GlyphIcon(Glyph.next, size: 18, color: AppColors.muted),
            ],
          ),
          if (trailing != null) ...[
            const SizedBox(height: Space.s2),
            trailing!,
          ],
        ],
      ),
    );
  }
}
