import 'package:design/components/one_line.dart';
import 'package:design/words/words.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import 'package:design/app_mark.dart';
import 'package:design/theme.dart';
import 'package:design/components/buttons.dart';
import 'package:design/components/colours.dart';
import 'package:design/keys.dart';
import 'package:design/shape.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';

import '../../../../core/messages/lock_messages.dart' show LockWords;
import '../../../../core/widgets/diagnostics_button.dart';

/// The page every lock screen form sits on: the mark, a [title], a
/// [hint] under it, the [fields], each a box of its own, what went wrong,
/// the main button and [extras] under it, such as 返回.
class LockForm extends StatelessWidget {
  const LockForm({
    super.key,
    required this.title,
    this.hint,
    required this.fields,
    this.action,
    required this.busy,
    required this.onSubmit,
    this.problem,
    this.waiting,
    this.extras = const [],
    this.actionKey,
  });

  /// Said in place of [problem] while the form may not be sent: the wait
  /// after too many wrong tries. The main button is off meanwhile.
  final String? waiting;

  final String title;
  final String? hint;
  final List<Widget> fields;

  /// The main button's words, such as 打開; null while there is nothing to
  /// send yet.
  final String? action;

  /// Working: the button shows a spinner and nothing can be tapped.
  final bool busy;
  final VoidCallback onSubmit;
  final String? problem;
  final List<Widget> extras;

  /// The main button's key, for tests.
  final Key? actionKey;

  @override
  Widget build(BuildContext context) {
    return LockPage(
      children: [
        const Center(child: AppMark(size: 60)),
        const SizedBox(height: Space.s4),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: TextSize.large,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (hint case final hint?) ...[
          const SizedBox(height: Space.s1),
          Sentence(hint, style: mutedSmall),
        ],
        const SizedBox(height: Space.s5),
        for (final (i, field) in fields.indexed) ...[
          if (i > 0) const SizedBox(height: Space.s2),
          field,
        ],
        if (waiting case final waiting?)
          ProblemLine(waiting, key: Keys.unlockWait)
        else
          ProblemLine(problem),
        const SizedBox(height: Space.s4),
        if (action case final action?)
          FilledButton(
            key: actionKey,
            onPressed: busy || waiting != null ? null : onSubmit,
            style: solidButton(
              AppColors.accent,
              minimumSize: Size.fromHeight(Controls.button),
              radius: Radii.large,
            ),
            child: busy ? const BusyMark() : Text(action),
          )
        else if (busy)
          const Center(child: CircularProgressIndicator()),
        ...extras,
      ],
    );
  }
}

/// A lock screen page: the paper, centred and no wider than 420, and
/// scrolling when the keyboard or large text needs it.
class LockPage extends StatelessWidget {
  const LockPage({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Space.s6),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// What went wrong, in the danger colour under the fields, with 匯出診斷
/// under it when it sends the person to the diagnostics
/// ([DiagnosticsButton]); nothing when [problem] is null or empty.
class ProblemLine extends StatelessWidget {
  const ProblemLine(this.problem, {super.key});

  final String? problem;

  @override
  Widget build(BuildContext context) {
    final text = problem;
    if (text == null || text.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: Space.s2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Sentence(text, style: dangerText),
          Center(child: DiagnosticsButton(text)),
        ],
      ),
    );
  }
}

/// The small spinner a main button shows while working.
class BusyMark extends StatelessWidget {
  const BusyMark({super.key});

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: 20,
      child: CircularProgressIndicator(
        strokeWidth: 2,
        // It turns on a solidButton of the accent or a kind colour.
        color: solidInk(AppColors.accent),
      ),
    );
  }
}

/// A quiet button under a lock form, such as 返回; greyed out while
/// [busy].
class LockLink extends StatelessWidget {
  const LockLink(this.label, this.onPressed, {super.key, this.busy = false});

  final String label;
  final VoidCallback onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return TextButton(onPressed: busy ? null : onPressed, child: Text(label));
  }
}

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

/// Runs the opening animation once, from the first frame on the screen
/// (the phone's own start screen shows only the paper colour, so there is
/// nothing to wait out), at once when the phone asks for less motion, and
/// calls `onDone` when it has played.
mixin OpeningAnimation<T extends StatefulWidget>
    on State<T>, TickerProviderStateMixin<T> {
  // Exception to motion: the splash is skipped while motion is off.
  late final opening = AnimationController(vsync: this, duration: splashTime)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed) openingDone();
    });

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
  const LockSplash({super.key, this.onDone});

  final VoidCallback? onDone;

  @override
  State<LockSplash> createState() => _LockSplashState();
}

class _LockSplashState extends State<LockSplash>
    with TickerProviderStateMixin, OpeningAnimation {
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

/// The fingerprint on a soft round tint, under the password.
class FingerprintButton extends StatelessWidget {
  const FingerprintButton(this.onTap, {super.key});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.accentTrack,
    shape: const CircleBorder(),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      key: Keys.fingerprint,
      onTap: onTap,
      child: const SizedBox.square(
        dimension: 58,
        child: Icon(
          Icons.fingerprint,
          size: 30,
          color: AppColors.accent,
          semanticLabel: LockWords.fingerprintOpens,
        ),
      ),
    ),
  );
}
