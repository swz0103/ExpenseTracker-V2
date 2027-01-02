import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'words/words.dart';
import 'theme.dart';
import 'keyboard.dart';
import 'keys.dart';
import 'shape.dart';
import 'sizes.dart';
import 'spacing.dart';

/// The app's one place for notes at the bottom (`MaterialApp`'s
/// `scaffoldMessengerKey`), so one can be shown from where there is no
/// screen at hand: [showNoteAnywhere].
final appMessenger = GlobalKey<ScaffoldMessengerState>();

/// Short feedback at the bottom, with an optional action.
void showNote(
  BuildContext context,
  String message, {
  String? action,
  VoidCallback? onAction,
  String? spoken,
}) => _note(
  ScaffoldMessenger.of(context),
  message,
  action: action,
  onAction: onAction,
  spoken: spoken,
);

/// [showNote] on [messenger], taken before its panel closed: for a
/// note told after the panel that asked for it is gone.
void showNoteOn(ScaffoldMessengerState messenger, String message) =>
    _note(messenger, message);

/// Tells [done], a change just made that can be taken back, with
/// 復原 to run [undo]: the one way such a change is told. A change
/// told this way is not asked about first; one that cannot be undone is
/// asked first (`confirm`) and then told with [showNote].
///
/// The note counts down the seconds it has left beside 復原 (「復原 · 5」,
/// confirmation level 1); [again] with [onAgain] puts a second button
/// before it, such as 再記一筆 after a record is kept. [spoken], when
/// given, is what a screen reader says for [done]. One told of what no
/// one asked for just now [waits] its turn behind the note showing,
/// rather than taking its place.
void showUndo(
  BuildContext context,
  String done,
  VoidCallback undo, {
  String? again,
  VoidCallback? onAgain,
  String? spoken,
  bool waits = false,
}) {
  final messenger = ScaffoldMessenger.of(context);
  final seconds = _secondsToAct(messenger);
  if (!waits) messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      content: UndoNote(
        seconds: seconds,
        done: done,
        spoken: spoken,
        undo: () {
          messenger.hideCurrentSnackBar();
          undo();
        },
        again: again,
        onAgain: onAgain == null
            ? null
            : () {
                messenger.hideCurrentSnackBar();
                onAgain();
              },
      ),
      persist: false,
      // Exception to motion: how long the note stays to be read.
      duration: Duration(seconds: seconds),
    ),
  );
}

/// How long a note with 復原 stays: the seconds its countdown starts at.
const undoSeconds = 5;

/// [undoSeconds], ten times as long while a screen reader is on (WCAG
/// 2.2.1): it reads the note out first, and its button is found by going
/// through the screen.
int _secondsToAct(ScaffoldMessengerState messenger) =>
    MediaQuery.accessibleNavigationOf(messenger.context)
    ? undoSeconds * 10
    : undoSeconds;

/// What [showUndo] shows: [done], then [again] when given, then 復原 with
/// the seconds left (「復原 · 5」). Read out as 「[done]」 and a button
/// 「復原，還有 N 秒」.
class UndoNote extends StatefulWidget {
  const UndoNote({
    super.key,
    required this.done,
    required this.undo,
    this.again,
    this.onAgain,
    this.spoken,
    this.seconds = undoSeconds,
  });

  /// How long the note stays, which its countdown starts at.
  final int seconds;
  final String done;

  /// What a screen reader says for [done]; [done] when null.
  final String? spoken;
  final VoidCallback undo;
  final String? again;
  final VoidCallback? onAgain;

  @override
  State<UndoNote> createState() => _UndoNoteState();
}

class _UndoNoteState extends State<UndoNote> {
  late var _left = widget.seconds;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_left <= 1) timer.cancel();
      setState(() => _left = math.max(0, _left - 1));
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final action = Shade.dark ? AppColors.accent : AppColors.selected;
    Widget button(String label, VoidCallback onTap, {Widget? after}) =>
        TextButton(
          key: Keys.snack(label),
          onPressed: onTap,
          style: TextButton.styleFrom(
            foregroundColor: action,
            minimumSize: const Size(Space.target, Controls.button),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [Text(label), ?after],
          ),
        );
    return Row(
      children: [
        Expanded(child: Text(widget.done, semanticsLabel: widget.spoken)),
        if ((widget.again, widget.onAgain) case (final again?, final onAgain?))
          button(again, onAgain),
        Semantics(
          container: true,
          label: Words.undoLeft(_left),
          button: true,
          // Its own tap is excluded with its words: without this one a
          // screen reader said a button it could not press.
          onTap: widget.undo,
          excludeSemantics: true,
          child: button(Words.undo, widget.undo, after: Text(' · $_left')),
        ),
      ],
    );
  }
}

/// [showNote] from code that has no screen of its own, such as what
/// answers a fault nobody caught: said over whatever screen is open.
/// False when the app has nowhere to say it yet.
bool showNoteAnywhere(String message) {
  final messenger = appMessenger.currentState;
  if (messenger == null) return false;
  _note(messenger, message);
  return true;
}

/// A note that waits its turn behind the one showing instead of taking
/// its place, said over whatever screen is open. True once it
/// was on screen to be read: it went by itself or was swiped away; false
/// when another note took its place first, or the app has nowhere to say
/// it yet.
Future<bool> queueNote(String message) async {
  final messenger = appMessenger.currentState;
  if (messenger == null) return false;
  final reason = await _note(messenger, message, replace: false).closed;
  return reason != SnackBarClosedReason.hide &&
      reason != SnackBarClosedReason.remove;
}

ScaffoldFeatureController<SnackBar, SnackBarClosedReason> _note(
  ScaffoldMessengerState messenger,
  String message, {
  String? action,
  VoidCallback? onAction,
  String? spoken,
  bool replace = true,
}) {
  final act = onAction;
  if (replace) messenger.hideCurrentSnackBar();
  return messenger.showSnackBar(
    SnackBar(
      content: Text(message, semanticsLabel: spoken),
      // A note with an action (復原) would stay until swiped away; every
      // note goes by itself, a little later when it offers one.
      persist: false,
      // Exception to motion: how long the note stays to be read, not a
      // movement; reduced motion must not make it vanish.
      duration: Duration(seconds: act == null ? 3 : _secondsToAct(messenger)),
      action: action == null || act == null
          ? null
          : SnackBarAction(
              key: Keys.snack(action),
              label: action,
              textColor: Shade.dark ? AppColors.accent : AppColors.selected,
              onPressed: act,
            ),
    ),
  );
}

/// Opens [builder] in a sheet from the bottom of the screen, full width,
/// as tall as its content and lifted over the keyboard. Every form and
/// picker in the app opens this way.
///
/// `capHeight` holds the sheet to `cap` of the screen at most (three
/// quarters unless given; 記一筆, its keypad under the form, more),
/// its own content scrolling past that: for a sheet already built to
/// scroll internally (a [Flexible] or [Expanded] region around whatever
/// can grow long). Left off for one not yet checked against that.
///
/// `height` instead makes the sheet that share of the screen however
/// much it holds, as [sheetHeight] for the pickers 記一筆 opens: one
/// picker after another, the sheet stays put. Its content fills it, and
/// scrolls inside it when longer.
/// Opens [builder] as a task over the whole screen with its own 取消 and
/// 完成, such as 排序帳戶 or 匯入: not a place to go back to, so not one
/// of the app frame's pages. The one way the app pushes a route itself.
Future<T?> openFullScreen<T>(BuildContext context, WidgetBuilder builder) =>
    Navigator.of(
      context,
    ).push<T>(MaterialPageRoute<T>(fullscreenDialog: true, builder: builder));

Future<T?> showSheet<T>(
  BuildContext context,
  WidgetBuilder builder, {
  bool capHeight = false,
  double cap = 0.75,
  double? height,
}) {
  // As showModalBottomSheet pushes it, as a [SheetRoute] so a form that
  // keeps its edits (EditGuard) can bring the sheet back up after a swipe.
  final navigator = Navigator.of(context);
  final words = MaterialLocalizations.of(context);
  letKeyboardGo();
  return navigator.push(
    SheetRoute<T>(
      capturedThemes: InheritedTheme.capture(
        from: context,
        to: navigator.context,
      ),
      isScrollControlled: true,
      // 關閉, not Flutter's name of the shade, 紗罩.
      barrierLabel: words.modalBarrierDismissLabel,
      barrierOnTapHint: words.scrimOnTapHint(words.bottomSheetLabel),
      modalBarrierColor: Theme.of(context).bottomSheetTheme.modalBarrierColor,
      useSafeArea: true,
      backgroundColor: AppColors.panel,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(Radii.largeIncreased),
        ),
      ),
      builder: (context) {
        final share = height;
        final screen = MediaQuery.sizeOf(context).height;
        // Over the keyboard, and without one over the phone's own bar at
        // the bottom, which covered a long form's last button.
        final inset =
            MediaQuery.viewInsetsOf(context).bottom +
            MediaQuery.paddingOf(context).bottom;
        final body = MediaQuery.removePadding(
          context: context,
          removeBottom: true,
          child: Builder(builder: builder),
        );
        final child = Padding(
          // The first words clear the rounded corners; no bar over them, as
          // a swipe down or a tap beside the sheet closes it (2026-12-25).
          padding: EdgeInsets.only(top: Space.s4, bottom: inset),
          child: share == null
              ? body
              : SizedBox(
                  height: math.max(
                    0.0,
                    math.min(screen * share, screen * 0.9 - inset),
                  ),
                  child: body,
                ),
        );
        if (!capHeight || share != null) return child;
        return ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * cap,
          ),
          child: child,
        );
      },
    ),
  );
}

/// The route [showSheet] opens: a bottom sheet that can be brought back
/// up ([riseAgain]) when a swipe that would close it was answered with
/// 繼續編輯 (EditGuard).
class SheetRoute<T> extends ModalBottomSheetRoute<T> {
  SheetRoute({
    required super.builder,
    required super.isScrollControlled,
    super.capturedThemes,
    super.barrierLabel,
    super.barrierOnTapHint,
    super.modalBarrierColor,
    super.useSafeArea,
    super.showDragHandle,
    super.backgroundColor,
    super.shape,
  });

  /// Slides the sheet back to where it stood, a swipe having taken it
  /// down while it stays open.
  void riseAgain() => controller?.forward();
}

/// The share of the screen the pickers 記一筆 opens take, all alike so
/// the sheet does not jump from one to the next.
const sheetHeight = 0.62;
