import 'dart:async';

import 'package:design/sizes.dart';
import 'package:design/theme.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:design/glyphs.dart';
import 'package:design/components/buttons.dart';
import 'package:design/keys.dart';

import '../messages/flow_messages.dart';

import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/motion.dart';

/// One stop of a [Tour]: the place it lights and what it says there.
final class TourStop {
  const TourStop({
    required this.target,
    required this.glyph,
    required this.title,
    this.detail,
    this.round = false,
    this.pad = 8,
  });

  /// The widget to light, found by its key once laid out.
  final GlobalKey target;

  /// What the place is, at the start of the card.
  final Glyph glyph;

  /// The one line said there.
  final String title;

  /// A short line under it, in small type.
  final String? detail;

  /// Lit by a circle, for a button; a rounded box otherwise.
  final bool round;

  /// Room around the widget inside the light.
  final double pad;
}

/// A short walk through the app's main places, over the whole screen: it
/// dims, a light moves from one place to the next with a ring spreading
/// from it, and a slim pill beside the light says what that place is for:
/// its glyph, a line and a small one under it, and a round button that
/// goes on (a tick at the last stop ends it). A tap on the dim, or back,
/// ends it at once.
class Tour extends StatefulWidget {
  const Tour({super.key, required this.stops, required this.onDone});

  final List<TourStop> stops;
  final VoidCallback onDone;

  @override
  State<Tour> createState() => _TourState();
}

class _TourState extends State<Tour> with TickerProviderStateMixin {
  var _index = 0;
  var _done = false;

  /// The places have been found and the tour has come in.
  var _shown = false;
  RRect? _from;
  RRect? _to;

  /// The whole tour coming in and going away.
  late final _fade = AnimationController(
    vsync: this,
    // Exception to motion: not run while motion is off (_still).
    duration: Motion.medium2,
  );

  /// The light moving to the next stop.
  late final _move = AnimationController(
    vsync: this,
    // Exception to motion: not run while motion is off (_still).
    duration: Motion.long2,
  );

  /// The ring spreading from the light, twice at each stop.
  late final _ring = AnimationController(
    vsync: this,
    // Exception to motion: not run while motion is off (_still).
    // Exception to the motion scale: a light pulsing to be noticed, not a
    // change from one state to another.
    duration: const Duration(milliseconds: 1600),
  );

  /// Spreads the ring twice; it ends at its widest, where it is clear.
  void _pulse() {
    if (_still) return;
    _ring
      ..value = 0
      ..repeat(count: 2);
  }

  Timer? _begin;

  bool get _still => MediaQuery.disableAnimationsOf(context);

  @override
  void initState() {
    super.initState();
    // After the page under it has come in, so the places stand still.
    _begin = Timer(const Duration(milliseconds: 360), () {
      if (!mounted) return;
      setState(() {
        _from = _to = _hole(0);
        _shown = true;
      });
      if (_still) {
        _fade.value = 1;
      } else {
        _fade.forward();
      }
      _pulse();
    });
  }

  @override
  void dispose() {
    _begin?.cancel();
    _fade.dispose();
    _move.dispose();
    _ring.dispose();
    super.dispose();
  }

  /// Where stop [i]'s light goes, in this overlay; null while its widget
  /// is not on screen.
  RRect? _hole(int i) {
    final stop = widget.stops[i];
    final target = stop.target.currentContext?.findRenderObject();
    final overlay = context.findRenderObject();
    if (target is! RenderBox || overlay is! RenderBox) return null;
    if (!target.attached || !target.hasSize) return null;
    final at = overlay.globalToLocal(target.localToGlobal(Offset.zero));
    final box = (at & target.size).inflate(stop.pad);
    if (!stop.round) {
      return RRect.fromRectAndRadius(
        box,
        const Radius.circular(Radii.largeIncreased),
      );
    }
    final side = math.max(box.width, box.height);
    return RRect.fromRectAndRadius(
      Rect.fromCenter(center: box.center, width: side, height: side),
      Radius.circular(side / 2),
    );
  }

  double get _t => Curves.easeInOutCubic.transform(_move.value);

  RRect? get _light {
    final from = _from, to = _to;
    if (from == null || to == null) return to ?? from;
    return RRect.lerp(from, to, _t);
  }

  void _next() {
    if (_index == widget.stops.length - 1) {
      unawaited(_finish());
      return;
    }
    final here = _light;
    setState(() {
      _index++;
      _from = here;
      _to = _hole(_index) ?? here;
    });
    if (_still) {
      _move.value = 1;
    } else {
      _move.forward(from: 0);
    }
    _pulse();
  }

  Future<void> _finish() async {
    if (_done) return;
    _done = true;
    if (!_still) await _fade.reverse();
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) unawaited(_finish());
      },
      // A dialog to a screen reader (A11Y-04): what lies under the dim is
      // neither read nor pressed, only the card is; from the moment the
      // tour is laid over the page, before its card has come in, and
      // outside the fade, which hides what it holds while it is clear
      // (review 128).
      child: BlockSemantics(
        child: FadeTransition(
          opacity: _fade,
          child: LayoutBuilder(
            builder: (context, box) => AnimatedBuilder(
              animation: Listenable.merge([_fade, _move, _ring]),
              builder: (context, _) => _layer(box.biggest),
            ),
          ),
        ),
      ),
    );
  }

  Widget _layer(Size screen) {
    final light = _light;
    // The card fades out at the old place and in at the new one, rather
    // than sliding across the light.
    final moving = _move.isAnimating;
    final settled = !moving || _t >= 0.5;
    final opacity = moving ? (2 * _t - 1).abs() : 1.0;
    final cardAt = settled ? _to : _from;
    final at = settled ? _index : _index - 1;
    // Coming up into place as it comes in, at the first stop and at each
    // new one.
    final rise = _still
        ? 0.0
        : moving
        ? (settled ? 8 * (1 - opacity) : 0.0)
        : 8 * (1 - _fade.value);
    return Stack(
      children: [
        // A tap on the dim ends the tour; a screen reader has 略過 on
        // the card for that.
        Positioned.fill(
          child: ExcludeSemantics(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => unawaited(_finish()),
              child: CustomPaint(
                painter: _Dim(light, moving ? 0 : _ring.value),
              ),
            ),
          ),
        ),
        if (_shown)
          _placed(
            cardAt,
            screen,
            // One card from stop to stop, faded out and in, never left
            // out of what a screen reader reads: the node a reader is
            // on, such as 下一步, stays while the light moves, and the
            // new stop's line is said as it comes (review 128).
            Opacity(
              opacity: opacity,
              alwaysIncludeSemantics: true,
              child: Transform.translate(
                offset: Offset(0, rise),
                child: _Card(
                  stop: widget.stops[at],
                  last: at == widget.stops.length - 1,
                  onNext: _next,
                  onSkip: () => unawaited(_finish()),
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// [card] under the light when the light is in the upper half of the
  /// screen, above it otherwise; low in the middle when the place could
  /// not be found.
  Widget _placed(RRect? light, Size screen, Widget card) {
    final under = light != null && light.center.dy < screen.height / 2;
    return Positioned(
      left: 16,
      right: 16,
      top: under ? light.bottom + 14 : null,
      bottom: under
          ? null
          : light == null
          ? screen.height * 0.3
          : screen.height - light.top + 14,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: card,
        ),
      ),
    );
  }
}

/// A stop's card on the app's paper colour: the stop's glyph on a
/// tinted circle beside its line and the small one under it; below them
/// 略過 and the round button that goes on, a tick at the last stop. A way
/// out in sight at every stop, not only a tap on the dim (D85), and on
/// the card, not over the page's own buttons at the top right (UX-03).
class _Card extends StatelessWidget {
  const _Card({
    required this.stop,
    required this.last,
    required this.onNext,
    required this.onSkip,
  });

  final TourStop stop;
  final bool last;
  final VoidCallback onNext;
  final VoidCallback onSkip;

  /// The same in dark mode as in light: the card stands on the dimmed
  /// screen, not on the page.
  static const _paper = AppColors.tourPaper;
  static const _tint = AppColors.tourTint;
  static const _ink = AppColors.tourInk;
  static const _accent = AppColors.tourAccent;
  static const _muted = AppColors.tourMuted;

  @override
  Widget build(BuildContext context) {
    final label = last ? '開始' : '下一步';
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(Radii.largeIncreased),
    );
    final card = DecoratedBox(
      key: Keys.tourCard,
      decoration: ShapeDecoration(
        shape: shape,
        shadows: const [
          BoxShadow(
            color: AppColors.tourShadow,
            blurRadius: 30,
            offset: Offset(0, 14),
          ),
        ],
      ),
      child: Material(
        color: _paper,
        shape: shape,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Space.s3,
            Space.s3,
            Space.s2,
            Space.s2,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: const BoxDecoration(
                      color: _tint,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: GlyphIcon(stop.glyph, size: 21, color: _accent),
                  ),
                  const SizedBox(width: Space.s3),
                  Expanded(child: _words()),
                ],
              ),
              const SizedBox(height: Space.s1),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    key: Keys.skipTour,
                    onPressed: onSkip,
                    style: wordButton(
                      _muted,
                      minimumSize: const Size(
                        Controls.wordWidth,
                        Controls.button,
                      ),
                    ),
                    child: const Text(FlowWords.skipTour),
                  ),
                  const SizedBox(width: Space.s2),
                  _nextButton(label),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    // A dialog's own frame: the reader starts here, names it by the
    // stop's line, then reads the line, the small one, 略過 and 下一步 in
    // turn (A11Y-04); a new stop is said as it comes.
    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: stop.title,
      liveRegion: true,
      child: card,
    );
  }

  /// The stop's line, with the small one under it when there is one.
  Widget _words() {
    final detail = stop.detail;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Read as the card's own name, so not again here.
        ExcludeSemantics(
          child: Text(
            stop.title,
            style: const TextStyle(
              fontSize: TextSize.body,
              fontWeight: FontWeight.w700,
              height: 1.35,
              color: _ink,
            ),
          ),
        ),
        if (detail != null)
          Text(
            detail,
            style: const TextStyle(
              fontSize: TextSize.caption,
              height: 1.4,
              color: _muted,
            ),
          ),
      ],
    );
  }

  /// The round button that goes on, [label] for a screen reader: a tick
  /// on the last stop, an arrow on the others.
  Widget _nextButton(String label) => Tooltip(
    message: label,
    child: Material(
      color: _accent,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onNext,
        child: SizedBox.square(
          dimension: 48,
          child: Center(
            child: last
                ? const Icon(
                    Icons.check_rounded,
                    size: 24,
                    // Exception to words on a fill: the tour's own accent,
                    // light on both themes.
                    color: AppColors.onSolid,
                  )
                : const GlyphIcon(
                    Glyph.arrow,
                    size: 21,
                    // Exception to words on a fill: the tour's own accent.
                    color: AppColors.onSolid,
                  ),
          ),
        ),
      ),
    ),
  );
}

/// The dimmed screen with the light cut out of it.
class _Dim extends CustomPainter {
  const _Dim(this.light, this.ring);

  final RRect? light;

  /// How far the ring has spread from the light, 0 to 1; none at 0.
  final double ring;

  static const _shade = AppColors.tourDim;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size);
    final hole = light;
    if (hole != null) path.addRRect(hole);
    canvas.drawPath(path, Paint()..color = _shade);
    if (hole == null || ring <= 0) return;
    final grow = 4 + 12 * Curves.easeOut.transform(ring);
    canvas.drawRRect(
      hole.inflate(grow),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = Color.fromRGBO(255, 255, 255, 0.55 * (1 - ring)),
    );
  }

  @override
  bool shouldRepaint(_Dim oldDelegate) =>
      oldDelegate.light != light || oldDelegate.ring != ring;
}
