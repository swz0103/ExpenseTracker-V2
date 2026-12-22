import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;

import 'package:design/glyphs.dart';
import 'package:design/haptics.dart';
import 'package:design/keys.dart';
import 'package:design/words/words.dart';
import 'package:design/components/colours.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/motion.dart';

/// A button a row shows when slid open.
final class SwipeAction {
  const SwipeAction(this.label, this.color, this.onTap);

  final String label;
  final Color color;
  final VoidCallback onTap;
}

/// A row that slides left to show [actions] (such as 編輯 and 刪除) and
/// stays open when let go. A tap anywhere else, on the row itself, or a
/// slide of another row closes it; only one row is open at a time. A
/// vertical drag still scrolls the list: only a horizontal one slides.
/// Screen readers get the actions as the row's own actions.
///
/// With [full], the row slides on past its buttons: beyond [fullAt] of its
/// width the phone ticks once, the buttons give way to 放開就刪除, and a
/// let-go there runs [full] at once, its undo the only way back (H1,
/// 2026-12-20). Short of it, it opens as before.
class SwipeActions extends StatefulWidget {
  const SwipeActions({
    super.key,
    required this.actions,
    required this.child,
    this.background = AppColors.group,
    this.full,
  });

  final List<SwipeAction> actions;
  final Widget child;

  /// What a slide all the way does; it is also one of [actions], so it
  /// has a button and a screen reader's action.
  final SwipeAction? full;

  /// How far, of the row's width, a slide runs [full].
  static const fullAt = 0.6;

  /// What the row is drawn on, so the buttons do not show through it.
  final Color background;

  /// Width of each button.
  static const buttonWidth = 76.0;

  @override
  State<SwipeActions> createState() => SwipeActionsState();
}

class SwipeActionsState extends State<SwipeActions>
    with SingleTickerProviderStateMixin {
  /// The row open now, closed when another opens.
  static final _open = ValueNotifier<SwipeActionsState?>(null);

  late final _slide = AnimationController(
    vsync: this,
    // Past 1 only with [SwipeActions.full]: then up to the row's width.
    upperBound: 1024,
    // Exception to motion: it follows the finger and settles where it is
    // let go, a move the person makes, not one made for them.
    duration: Motion.short4,
  );

  double get _width => widget.actions.length * SwipeActions.buttonWidth;

  /// The row's own width, taken as a slide starts: measured then rather
  /// than at each build, which a save on the list would pay for.
  double _row = 0;

  /// How far the row slides, at most: its buttons' width, or all of it
  /// with [SwipeActions.full].
  double get _most => widget.full == null || _row <= _width ? 1 : _row / _width;

  /// Whether the slide is past [SwipeActions.fullAt]: let go, it runs
  /// [SwipeActions.full].
  bool get _past =>
      widget.full != null &&
      _row > _width &&
      _slide.value * _width >= _row * SwipeActions.fullAt;

  /// Whether the buttons show, even partly.
  bool get isOpen => _slide.value > 0;

  void open() {
    final other = _open.value;
    if (other != null && other != this) other.close();
    _open.value = this;
    _slide.animateTo(1, curve: Curves.easeOutCubic);
  }

  void close() {
    if (_open.value == this) _open.value = null;
    _slide.animateTo(0, curve: Curves.easeOutCubic);
  }

  void _start(DragStartDetails _) {
    _row = context.size?.width ?? 0;
    final other = _open.value;
    if (other != null && other != this) other.close();
  }

  void _update(DragUpdateDetails details) {
    final was = _past;
    _slide.value = (_slide.value - (details.primaryDelta ?? 0) / _width).clamp(
      0,
      _most,
    );
    // One tick as the slide crosses the line, either way.
    if (_past != was) Haptics.medium();
  }

  void _end(DragEndDetails details) {
    if (_past) {
      if (_open.value == this) _open.value = null;
      _slide.value = 0;
      widget.full!.onTap();
      return;
    }
    final speed = details.primaryVelocity ?? 0;
    if (speed < -Motion.flingSpeed ||
        (speed <= Motion.flingSpeed && _slide.value > 0.5)) {
      open();
    } else {
      close();
    }
  }

  @override
  void dispose() {
    if (_open.value == this) _open.value = null;
    _slide.dispose();
    super.dispose();
  }

  Widget _buttons() {
    final full = widget.full;
    if (full != null && _past) return _letGo(full);
    // Slid past its buttons, the last one, the full action's, widens.
    final last = widget.actions.last;
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        for (final a in widget.actions)
          if (full != null && a == last && _slide.value > 1)
            SizedBox(
              width:
                  _slide.value * _width - (_width - SwipeActions.buttonWidth),
              child: _button(a),
            )
          else
            SizedBox(width: SwipeActions.buttonWidth, child: _button(a)),
      ],
    );
  }

  /// What shows past the line: let go and [full] runs.
  Widget _letGo(SwipeAction full) => ColoredBox(
    color: chosenFill(full.color),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.s5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          GlyphIcon(Glyph.close, size: 18, color: chosenInk(full.color)),
          const SizedBox(width: Space.s2),
          Flexible(
            child: Text(
              Words.releaseToDelete,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                color: chosenInk(full.color),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _button(SwipeAction a) => Material(
    color: chosenFill(a.color),
    child: InkWell(
      key: Keys.swipe(a.label),
      onTap: () {
        close();
        a.onTap();
      },
      child: Center(
        child: ExcludeSemantics(
          child: Text(
            a.label,
            style: TextStyle(
              color: chosenInk(a.color),
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (widget.actions.isEmpty) return widget.child;
    return Semantics(
      customSemanticsActions: {
        for (final a in widget.actions)
          CustomSemanticsAction(label: a.label): a.onTap,
      },
      child: TapRegion(
        onTapOutside: (_) {
          if (isOpen) close();
        },
        child: GestureDetector(
          onHorizontalDragStart: _start,
          onHorizontalDragUpdate: _update,
          onHorizontalDragEnd: _end,
          child: ClipRect(
            child: AnimatedBuilder(
              animation: _slide,
              builder: (context, row) => Stack(
                children: [
                  // Built only while showing, so a closed row holds no
                  // hidden buttons.
                  if (isOpen) Positioned.fill(child: _buttons()),
                  Transform.translate(
                    key: const ValueKey('row'),
                    offset: Offset(-_slide.value * _width, 0),
                    child: Stack(
                      children: [
                        row!,
                        // While open, a tap on the row closes it rather
                        // than opening the entry.
                        if (isOpen)
                          Positioned.fill(
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: close,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              // A Material, not a plain colour, so the row's own ink
              // still shows on it.
              child: Material(color: widget.background, child: widget.child),
            ),
          ),
        ),
      ),
    );
  }
}
