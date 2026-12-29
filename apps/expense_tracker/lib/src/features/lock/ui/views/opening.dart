import 'dart:async';

import 'package:design/app_mark.dart';
import 'package:design/motion.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';
import 'package:flutter/material.dart';

/// How long the opening animation takes: the mark comes in, its bars
/// grow one after another and the arrow is drawn.
// Exception to the motion scale: the opening is played whole, not a change
// from one state to another.
const splashTime = Duration(milliseconds: 1400);

/// The mark as the opening animation draws it, [t] from 0 to 1 over
/// [splashTime].
class OpeningMark extends StatelessWidget {
  const OpeningMark({super.key, required this.t, this.size = 112});

  final double t;
  final double size;

  static double _part(double t, double from, double to, Curve curve) =>
      curve.transform(((t - from) / (to - from)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    final tile = _part(t, 0, 0.23, Curves.easeOutCubic);
    double bar(int i) =>
        _part(t, 0.16 + 0.086 * i, 0.46 + 0.086 * i, Curves.easeOutBack);
    return Opacity(
      opacity: tile,
      child: Transform.scale(
        scale: 0.7 + 0.3 * tile,
        child: AppMark(
          size: size,
          bars: (bar(0), bar(1), bar(2)),
          arrow: _part(t, 0.57, 0.96, Curves.easeOut),
        ),
      ),
    );
  }
}

/// How far the opening of this start has played, for the screens that play
/// it one after the other: a ledger opened by a fingerprint, or without a
/// password, is often open before the opening ends, and the lock screen
/// that began it is gone. [AfterOpening] plays the rest.
final class OpeningRun {
  double _at = 1;
  final _waiting = <VoidCallback>[];

  /// Whether one has begun and not ended.
  bool get playing => _at < 1;

  /// Runs [then] once the opening has played: at once when none does.
  void whenPlayed(VoidCallback then) => playing ? _waiting.add(then) : then();

  /// It will not go on: something else has taken the screen.
  void stop() => _reached(1);

  void _reached(double at) {
    _at = at;
    if (playing) return;
    final waited = [..._waiting];
    _waiting.clear();
    for (final then in waited) {
      then();
    }
  }
}

/// Runs the opening animation once, from the first frame on the screen
/// (the phone's own start screen shows only the paper colour, so there is
/// nothing to wait out), or from where [run] left it, at once when the
/// phone asks for less motion, and calls `onDone` when it has played.
mixin OpeningAnimation<T extends StatefulWidget>
    on State<T>, TickerProviderStateMixin<T> {
  late final AnimationController opening =
      // Exception to motion: the splash is skipped while motion is off.
      AnimationController(vsync: this, duration: splashTime, value: _from)
        ..addListener(() => run?._reached(opening.value))
        ..addStatusListener((status) {
          if (status == AnimationStatus.completed) openingDone();
        });

  /// The run it is part of; none when no other screen goes on with it.
  OpeningRun? get run => null;

  double get _from => switch (run) {
    final run? when run.playing => run._at,
    _ => 0,
  };

  var _started = false;

  /// Called once the mark is fully drawn.
  void openingDone() {}

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (opening.isAnimating || opening.isCompleted) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      // After this frame: what follows the animation may change the
      // screens above this one.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) opening.value = 1;
      });
    } else if (!_started) {
      _started = true;
      if (run?.playing ?? false) {
        // Gone on with in the very frame it is taken over in.
        unawaited(opening.forward());
        return;
      }
      run?._reached(0);
      // Once the first frame is drawn, so the start is seen.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !opening.isCompleted) unawaited(opening.forward());
      });
    }
  }

  @override
  void dispose() {
    opening.dispose();
    super.dispose();
  }
}

/// The opening animation on the paper colour of the app, while a ledger
/// without a password opens; [onDone] once it has played.
class LockSplash extends StatefulWidget {
  const LockSplash({super.key, this.run, this.onDone});

  /// Gone on with where another screen left it, and left for the next.
  final OpeningRun? run;
  final VoidCallback? onDone;

  @override
  State<LockSplash> createState() => _LockSplashState();
}

class _LockSplashState extends State<LockSplash>
    with TickerProviderStateMixin, OpeningAnimation {
  @override
  OpeningRun? get run => widget.run;

  @override
  void openingDone() => widget.onDone?.call();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: Center(
        child: Semantics(
          label: Words.appName,
          child: AnimatedBuilder(
            animation: opening,
            builder: (context, _) => OpeningMark(t: opening.value),
          ),
        ),
      ),
    );
  }
}

/// What [builder] makes, once the opening has played: one that still plays
/// as this comes is played to its end first, never cut off, and the screen
/// then comes in over it.
class AfterOpening extends StatefulWidget {
  const AfterOpening({super.key, required this.run, required this.builder});

  final OpeningRun run;
  final WidgetBuilder builder;

  @override
  State<AfterOpening> createState() => _AfterOpeningState();
}

class _AfterOpeningState extends State<AfterOpening> {
  /// Whether it came while the opening played.
  late final _during = widget.run.playing;
  late var _playing = _during;

  @override
  Widget build(BuildContext context) {
    if (!_during) return widget.builder(context);
    return AnimatedSwitcher(
      duration: Motion.of(context, Motion.medium2),
      layoutBuilder: (current, before) =>
          Stack(fit: StackFit.expand, children: [...before, ?current]),
      child: _playing
          ? LockSplash(
              key: const ValueKey('opening'),
              run: widget.run,
              onDone: () {
                if (mounted) setState(() => _playing = false);
              },
            )
          : KeyedSubtree(
              key: const ValueKey('after'),
              child: widget.builder(context),
            ),
    );
  }
}
