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
    this.second,
    this.message = false,
    this.more = const [],
    this.below = const [],
    this.amount,
    this.tone = AppColors.negative,
    this.end,
  });

  /// The icon and colour it is known by.
  final (Glyph, Color) mark;
  final String title;

  /// What is told of it under its name, on one line; a [message] on as
  /// many as it takes.
  final TextSpan line;

  /// More of it on a line of its own, where large words leave no room
  /// beside [line].
  final TextSpan? second;

  /// Whether [line] is a message no reader could read, which is judged by
  /// all its words.
  final bool message;

  /// What is told of it under [line], each on a line of its own, as of a
  /// trade in shares; with any, the amount stands at the end of the last,
  /// and what is [below] comes under that.
  final List<TextSpan> more;
  final List<TextSpan> below;

  /// All of it as a screen reader says it, the amount included.
  final String spoken;
  final VoidCallback? onTap;
  final String? amount;

  /// The colour of [amount]: spent, unless it says another.
  final Color tone;
  final Widget? end;

  @override
  Widget build(BuildContext context) {
    final (glyph, color) = mark;
    final paid = switch (amount) {
      final amount? => Text(
        amount,
        style: TextStyle(
          fontSize: TextSize.title,
          fontWeight: FontWeight.w600,
          color: tone,
        ),
      ),
      null => null,
    };
    // Large words leave the shop no room beside the amount: it goes on the
    // line under it.
    final under =
        paid != null && !message && (more.isNotEmpty || largeText(context));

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
                Expanded(child: _words(under ? paid : null)),
                if (paid != null && !under) ...[
                  const SizedBox(width: Space.s2),
                  paid,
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

  /// The shop, and what is told of it, with [paid] on the same line when
  /// it stands there.
  Widget _words(Widget? paid) => Column(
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
      if (more.isNotEmpty)
        for (final part in [line, ...more.take(more.length - 1)])
          Text.rich(part, style: mutedSmall),
      if (message)
        Text.rich(line, style: mutedSmall)
      else if (paid != null)
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: Space.s2,
            children: [
              Text.rich(more.lastOrNull ?? line, style: mutedSmall),
              if (second case final second?)
                Text.rich(second, style: mutedSmall),
              paid,
            ],
          ),
        )
      else
        for (final part in [line, ?second])
          if (part.children == null)
            OneLine(part.text ?? '', style: mutedSmall)
          else
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text.rich(part, maxLines: 1, style: mutedSmall),
            ),
      for (final part in below) Text.rich(part, style: mutedSmall),
    ],
  );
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
