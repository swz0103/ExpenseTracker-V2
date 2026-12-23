import 'package:design/design_system.dart';
import 'package:design/display/date.dart';
import 'package:design/glyphs.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:ledger_entries/model/capture.dart';

import '../calc/mail_reader.dart';
import '../calc/notice.dart';
import '../model/words.dart';

/// One purchase of 通知匣 or 處理過的: its [mark], the shop over a small
/// [line], and what stands at the right of them ([end]), its amount and a
/// tick or a button. A tap on the words is [onTap].
class CaptureRow extends StatelessWidget {
  const CaptureRow({
    super.key,
    required this.mark,
    required this.title,
    required this.line,
    required this.spoken,
    required this.onTap,
    this.message = false,
    this.amount,
    this.end,
  });

  /// The icon and colour it is known by.
  final (Glyph, Color) mark;
  final String title;

  /// What is told of it under its name: words alone on one line, those
  /// with a part set apart, or a [message], on as many as they take.
  final TextSpan line;

  /// Whether [line] is a message no reader could read, which is judged by
  /// all its words.
  final bool message;

  /// All of it as a screen reader says it, the amount included.
  final String spoken;
  final VoidCallback? onTap;
  final String? amount;
  final Widget? end;

  @override
  Widget build(BuildContext context) {
    final (glyph, color) = mark;
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        OneLine(
          title,
          style: const TextStyle(
            fontSize: TextSize.body,
            fontWeight: FontWeight.w700,
          ),
        ),
        switch (line.text) {
          final words? when line.children == null && !message => OneLine(
            words,
            style: mutedSmall,
          ),
          _ => Text.rich(line, style: mutedSmall),
        },
      ],
    );
    final row = Semantics(
      button: onTap != null,
      label: spoken,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Space.s14),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.s2),
            child: Row(
              children: [
                RoundIcon(glyph, color, size: IconTile.medium),
                const SizedBox(width: Space.s3),
                Expanded(child: words),
                if (amount case final amount?) ...[
                  const SizedBox(width: Space.s2),
                  Text(
                    amount,
                    style: const TextStyle(
                      fontSize: TextSize.title,
                      fontWeight: FontWeight.w600,
                      color: AppColors.negative,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
    final end = this.end;
    return end == null
        ? row
        : Row(
            children: [
              Expanded(child: row),
              end,
            ],
          );
  }
}

/// What the shop of [capture] is called where it is not known: what the
/// bank says the money went on; where it was heard of, for one that could
/// not be read.
String shopOf(Capture capture, {String? known}) {
  final shop = known ?? capture.merchant;
  if (shop.isNotEmpty) return shop;
  return capture.text == null
      ? capture.kind ?? CaptureWords.noShop
      : sourceLabel(capture.sources.first.from);
}

/// When [capture] was spent, as a list of recent events tells it: an
/// e-invoice and a line of a bill have only their day.
String whenOf(Capture capture, DateTime today) =>
    MailReader.of(capture)?.dayAlone ?? false
    ? relativeDay(capture.at, today: today)
    : formatWhen(capture.at, today: today);
