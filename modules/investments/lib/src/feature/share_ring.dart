import 'dart:math' as math;

import 'package:core/percent/percent.dart' show partTenths;
import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/invest_colors.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../calc/holding_shares.dart';
import '../model/words.dart';

/// The colour of the part at [place] of the ring, and of its line in the
/// key; the smaller ones together are grey.
Color _colorOf(HoldingShare share, int place) => markOf(
  share.code == null ? InvestColors.others : InvestColors.parts[place],
);

/// What is held as a ring of [shares]: each part from its colour to a
/// lighter one, none apart from the next but for a hair line, clockwise
/// from the top; [child] in the middle. A screen reader is told the parts
/// by the key ([ShareKey]) instead.
class ShareRing extends StatelessWidget {
  const ShareRing({
    super.key,
    required this.shares,
    required this.size,
    this.child,
  });

  final List<HoldingShare> shares;

  /// The ring's width and height.
  final double size;
  final Widget? child;

  /// How thick the ring is.
  static const band = 22.0;

  /// The room across the middle of a ring [size] wide for a line of words:
  /// a little less than the hole, which is narrower above its middle.
  static double roomIn(double size) => size - band * 2 - Space.s3;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(
      painter: _RingPainter(
        parts: [
          for (final (i, share) in shares.indexed)
            (share.value, _colorOf(share, i)),
        ],
        ground: AppColors.paper,
      ),
      child: child == null
          ? null
          : Center(
              child: SizedBox(width: roomIn(size), child: child),
            ),
    ),
  );
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.parts, required Color ground})
    // The colour as it is now: a Shade is the same object in light and
    // dark, so a repaint could not tell.
    : ground = Color(ground.toARGB32());

  final List<(int, Color)> parts;
  final Color ground;

  @override
  void paint(Canvas canvas, Size size) {
    final total = parts.fold(0, (sum, part) => sum + part.$1);
    if (total <= 0) return;
    final middle = size.center(Offset.zero);
    final radius = (size.shortestSide - ShareRing.band) / 2;
    final box = Rect.fromCircle(center: middle, radius: radius);
    final ends = <double>[];
    var from = -math.pi / 2;
    for (final (value, color) in parts) {
      final sweep = value / total * 2 * math.pi;
      canvas.drawArc(
        box,
        from,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = ShareRing.band
          ..shader = SweepGradient(
            endAngle: sweep,
            colors: [color, Color.lerp(color, ground, 0.35)!],
            transform: GradientRotation(from),
          ).createShader(box),
      );
      ends.add(from);
      from += sweep;
    }
    if (parts.length < 2) return;
    final line = Paint()
      ..color = ground
      ..strokeWidth = 1;
    for (final end in ends) {
      final way = Offset(math.cos(end), math.sin(end));
      canvas.drawLine(
        middle + way * (radius - ShareRing.band / 2),
        middle + way * (radius + ShareRing.band / 2),
        line,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.ground != ground || !_same(old.parts, parts);

  static bool _same(List<(int, Color)> a, List<(int, Color)> b) =>
      a.length == b.length && a.indexed.every((part) => part.$2 == b[part.$1]);
}

/// The key of a [ShareRing]: each part's colour, its name of [names] and
/// how much of the whole it is. When the smaller ones are one part, a tap
/// anywhere on the key shows them all ([onOthers]).
class ShareKey extends StatelessWidget {
  const ShareKey({
    super.key,
    required this.shares,
    required this.names,
    required this.onOthers,
  });

  final List<HoldingShare> shares;

  /// What each stock is called, by code.
  final Map<String, String> names;
  final VoidCallback onOthers;

  static const _nameStyle = TextStyle(fontSize: TextSize.small);
  static const _percentStyle = TextStyle(
    fontSize: TextSize.small,
    fontWeight: FontWeight.w700,
  );
  static const _dot = 10.0;

  /// Each part's name and its share of the whole, 100% all told.
  List<(String, String)> get _lines {
    final tenths = partTenths([for (final share in shares) share.value]);
    return [
      for (final (i, share) in shares.indexed)
        (_nameOf(share), tenthsPercent(tenths[i])),
    ];
  }

  /// How wide the key is with every name whole.
  double widthIn(BuildContext context) {
    var name = 0.0, percent = 0.0;
    for (final (n, p) in _lines) {
      name = math.max(name, wordsWidth(context, n, _nameStyle));
      percent = math.max(percent, wordsWidth(context, p, _percentStyle));
    }
    // Rounded up, so a name is never a hair too wide for its room.
    return _dot + Space.s2 + name.ceil() + Space.s1 + percent.ceil();
  }

  @override
  Widget build(BuildContext context) {
    final lines = _lines;
    final key = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, (name, percent)) in lines.indexed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.half),
            child: _line(name, percent, _colorOf(shares[i], i)),
          ),
      ],
    );
    final said = ListWords.shares([
      for (final (name, percent) in lines) ListWords.share(name, percent),
    ]);
    if (shares.every((share) => share.code != null)) {
      return Semantics(
        container: true,
        label: said,
        excludeSemantics: true,
        child: key,
      );
    }
    return Semantics(
      container: true,
      button: true,
      label: said,
      hint: ListWords.seeHoldings,
      onTap: onOthers,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(Radii.small),
        onTap: onOthers,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Space.target),
          child: key,
        ),
      ),
    );
  }

  String _nameOf(HoldingShare share) => switch (share.code) {
    final code? => names[code] ?? code,
    null => ListWords.others(countOf(share.count, CountUnit.stocks)),
  };

  static Widget _line(String name, String percent, Color color) => Row(
    children: [
      Container(
        width: _dot,
        height: _dot,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(Radii.extraSmall),
        ),
      ),
      const SizedBox(width: Space.s2),
      Expanded(child: OneLine(name, style: _nameStyle)),
      const SizedBox(width: Space.s1),
      Text(percent, style: _percentStyle),
    ],
  );
}
