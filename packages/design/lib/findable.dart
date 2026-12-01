import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import 'motion.dart';
import 'shape.dart';
import 'theme.dart';

import 'package:shell/setting_topic.dart';

/// How long a page opened on a setting waits for its card before it says
/// the card is not there: a card may come only once the phone has said
/// what it offers, as the reminders' phone strip does.
const findGrace = Duration(seconds: 2);

/// The setting a search looked for, told to the [Findable]s of the page
/// under it; none when the page was opened another way. When no
/// [Findable] of it has shown by [findGrace], [onMissing] is called,
/// once, for the page to say so rather than frame nothing.
class FindScope extends StatefulWidget {
  const FindScope({
    super.key,
    required this.sought,
    required this.child,
    this.onMissing,
  });

  final SettingTopic? sought;
  final Widget child;
  final VoidCallback? onMissing;

  static SettingTopic? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_Sought>()?.sought;

  /// Tells the scope above [context] that its setting was shown.
  static void found(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_Sought>()?.found();

  @override
  State<FindScope> createState() => _FindScopeState();
}

class _FindScopeState extends State<FindScope> {
  Timer? _wait;
  var _found = false;

  @override
  void initState() {
    super.initState();
    if (widget.sought != null && widget.onMissing != null) {
      _wait = Timer(findGrace, () {
        if (mounted && !_found) widget.onMissing?.call();
      });
    }
  }

  @override
  void dispose() {
    _wait?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _Sought(
    sought: widget.sought,
    found: () => _found = true,
    child: widget.child,
  );
}

class _Sought extends InheritedWidget {
  const _Sought({
    required this.sought,
    required this.found,
    required super.child,
  });

  final SettingTopic? sought;
  final VoidCallback found;

  @override
  bool updateShouldNotify(_Sought oldWidget) => sought != oldWidget.sought;
}

/// [child], a setting search finds by [topic]. When the page was opened
/// on it ([FindScope]), it is scrolled into view, framed in the accent for
/// a moment, and a screen reader says it was found. While the phone asks
/// for less motion, the frame stays without fading, and the page does not
/// glide to it.
class Findable extends StatefulWidget {
  const Findable({super.key, required this.topic, required this.child});

  final SettingTopic topic;
  final Widget child;

  @override
  State<Findable> createState() => _FindableState();
}

class _FindableState extends State<Findable>
    with SingleTickerProviderStateMixin {
  /// Shown once, when the page opens on it; null before and after.
  AnimationController? _glow;

  /// Framed for good: motion is off.
  var _still = false;

  /// Whether it has been shown for this opening.
  var _shown = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_shown || FindScope.of(context) != widget.topic) return;
    _shown = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => _show());
  }

  void _show() {
    if (!mounted) return;
    FindScope.found(context);
    _still = MediaQuery.disableAnimationsOf(context);
    if (!_still) {
      // Held for most of the time, then faded out.
      _glow = AnimationController(
        vsync: this,
        duration: Motion.of(context, Motion.extraLong1 * 3),
      )..forward();
    }
    setState(() {});
    Scrollable.ensureVisible(
      context,
      alignment: 0.3,
      duration: Motion.of(context, Motion.medium2),
    ).ignore();
    SemanticsService.sendAnnouncement(
      View.of(context),
      widget.topic.foundSaid,
      Directionality.of(context),
    ).ignore();
  }

  @override
  void dispose() {
    _glow?.dispose();
    super.dispose();
  }

  Widget _framed(double strength) => strength <= 0
      ? widget.child
      : Container(
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(Radii.large),
            border: Border.all(
              color: AppColors.accent.withValues(alpha: strength),
              width: 3,
            ),
          ),
          child: widget.child,
        );

  @override
  Widget build(BuildContext context) {
    if (_still) return _framed(1);
    final glow = _glow;
    if (glow == null) return widget.child;
    return AnimatedBuilder(
      animation: glow,
      builder: (context, child) =>
          _framed(1 - const Interval(0.7, 1).transform(glow.value)),
    );
  }
}
