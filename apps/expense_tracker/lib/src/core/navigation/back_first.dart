import 'package:flutter/widgets.dart';

/// What the page open does with a press of the system back before the app
/// frame leaves it, such as closing its search. Each [BackFirst] on the
/// page puts one in; the frame asks [take] first.
///
/// Not a [PopScope] on the page: every one of a route hears the press, the
/// frame's too, and the page would be left all the same.
final class BackSteps {
  final _open = <_BackFirstState>[];

  /// Runs the last step put in that has something to close now; false when
  /// none has, and the press is the frame's.
  bool take() {
    for (final step in _open.reversed) {
      if (step.widget.onBack case final close?) {
        close();
        return true;
      }
    }
    return false;
  }
}

/// A part of a page that answers the system back itself while [onBack] is
/// given.
class BackFirst extends StatefulWidget {
  const BackFirst({
    super.key,
    required this.steps,
    required this.onBack,
    required this.child,
  });

  /// The app frame's; null where there is no frame to ask first.
  final BackSteps? steps;

  /// Closes what is open; null while nothing is.
  final VoidCallback? onBack;
  final Widget child;

  @override
  State<BackFirst> createState() => _BackFirstState();
}

class _BackFirstState extends State<BackFirst> {
  @override
  void initState() {
    super.initState();
    widget.steps?._open.add(this);
  }

  @override
  void didUpdateWidget(BackFirst old) {
    super.didUpdateWidget(old);
    if (old.steps == widget.steps) return;
    old.steps?._open.remove(this);
    widget.steps?._open.add(this);
  }

  @override
  void dispose() {
    widget.steps?._open.remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
