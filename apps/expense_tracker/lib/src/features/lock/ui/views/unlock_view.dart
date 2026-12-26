import 'dart:math' show min;

import 'package:flutter/material.dart';

import 'package:design/app_mark.dart';
import 'package:design/theme.dart';
import 'package:design/components/buttons.dart';
import 'package:design/components/colours.dart';
import 'package:design/controls.dart';
import 'package:design/glyphs.dart';
import 'package:design/keys.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/motion.dart';
import 'package:design/password_field.dart' show SecretKeyboard;
import 'package:design/words/words.dart';

import '../../../../core/messages/lock_messages.dart' show LockWords;
import '../../../../core/widgets/diagnostics_button.dart';
import 'lock_parts.dart' show FingerprintButton;

/// Opening a ledger with its password, on the welcome's ground: the mark
/// and the name, a box with the password as dots that fill in as it is
/// typed (the field itself is not shown; the keyboard comes up by itself,
/// and its enter key or the arrow in the box opens), the fingerprint under
/// it when the phone can, and 忘記密碼？ for the recovery code.
///
/// With [arrive], it follows the opening animation: the mark moves up
/// from the middle and shrinks into place while the rest comes in.
class UnlockView extends StatefulWidget {
  const UnlockView({
    super.key,
    required this.password,
    required this.busy,
    required this.onSubmit,
    required this.onRecovery,
    this.onDevice,
    this.onBack,
    this.problem,
    this.waiting,
    this.arrive = false,
  });

  /// The arrow in the box: a tap opens with what was typed, or, with
  /// nothing typed, brings the keyboard up.
  static const openKey = ValueKey('unlock-open');

  /// Said in place of [problem] while the password may not be typed: the
  /// wait after too many wrong ones, counting down. The fingerprint and
  /// the recovery link stay as they are.
  final String? waiting;

  final TextEditingController password;
  final bool busy;
  final VoidCallback onSubmit;

  /// Uses the recovery code instead: 忘記密碼？.
  final VoidCallback onRecovery;

  /// Asks for the fingerprint or face; none when the phone cannot.
  final VoidCallback? onDevice;

  /// Back to the first screen; none when there is nothing to go back to.
  final VoidCallback? onBack;
  final String? problem;

  /// Just after the opening animation, which this carries on from.
  final bool arrive;

  @override
  State<UnlockView> createState() => _UnlockViewState();
}

class _UnlockViewState extends State<UnlockView>
    with SingleTickerProviderStateMixin {
  final _focus = FocusNode();

  /// The mark settling and the rest coming in, after the opening.
  late final _settle = AnimationController(
    vsync: this,
    // Exception to motion: not run while motion is off (see build).
    duration: Motion.long4,
  );

  /// The most dots shown; a longer password keeps the row this full.
  static const _most = 18;

  /// A dot with its gap, wide; closer together once they fill the box.
  static const _dotSlot = 20.0;

  /// What a screen reader is told, once, when a wait begins and when it
  /// ends: the countdown itself changes every second and is not read out.
  String _said = '';

  @override
  void initState() {
    super.initState();
    if (!widget.arrive) {
      _settle.value = 1;
      WidgetsBinding.instance.addPostFrameCallback((_) => _type());
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_settle.isAnimating || _settle.isCompleted) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _settle.value = 1;
      WidgetsBinding.instance.addPostFrameCallback((_) => _type());
    } else {
      _settle.forward().whenComplete(_type);
    }
  }

  @override
  void didUpdateWidget(UnlockView old) {
    super.didUpdateWidget(old);
    // A wrong password: the dots empty for the next try.
    if (widget.problem != null && old.problem != widget.problem) {
      widget.password.clear();
      _type();
    }
    // The wait began: what was typed goes. It ended: the keyboard is
    // back for the next try.
    if (widget.waiting != null && old.waiting == null) {
      widget.password.clear();
      _focus.unfocus();
      _said = widget.waiting!;
    } else if (widget.waiting == null && old.waiting != null) {
      _said = '可以再輸入密碼了';
      _type();
    } else if (widget.problem != null && old.problem != widget.problem) {
      _said = widget.problem!;
    } else if (widget.problem == null && old.problem != null) {
      // Cleared, so the same words said again are read again.
      _said = '';
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    _settle.dispose();
    super.dispose();
  }

  /// Brings the keyboard up for the password: also when the field has the
  /// focus still, as after the phone's back put the keyboard away (A56,
  /// G20).
  void _type() {
    if (!mounted || widget.busy || widget.waiting != null) return;
    if (_focus.hasFocus) {
      _focus.context
          ?.findAncestorStateOfType<EditableTextState>()
          ?.requestKeyboard();
    } else {
      _focus.requestFocus();
    }
  }

  void _submit() {
    if (widget.busy || widget.waiting != null) return;
    if (widget.password.text.isEmpty) return;
    widget.onSubmit();
  }

  /// The group's fixed parts, top to bottom, so the mark's place is known
  /// before it is laid out (it moves there from the middle).
  static const _mark = 72.0;
  static const _nameBox = 32.0;
  static const _problemBox = 34.0;
  static const _box = 50.0;

  /// The fingerprint's room; less with none, for the spinner alone.
  double get _printBox => widget.onDevice == null ? 28 : 58;
  static const _height =
      _mark +
      Space.s4 +
      _nameBox +
      Space.s5 +
      _box +
      _problemBox +
      6 +
      Space.target;

  /// [_height] with the words' boxes grown for the text size, and the
  /// room of 匯出診斷 when it shows under the problem.
  double _heightFor(double scale) =>
      _height +
      _printBox +
      (scale - 1) * (_nameBox + _box + _problemBox + Space.target) +
      (DiagnosticsButton.shows(context, _sendable) ? Space.target * scale : 0);

  /// The problem 匯出診斷 may show under: none while the wait is said.
  String? get _sendable => widget.waiting == null ? widget.problem : null;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: AnimatedBuilder(
        animation: _settle,
        builder: (context, _) => _page(),
      ),
    );
  }

  Widget _page() {
    final move = Curves.easeInOutCubic.transform(_settle.value);
    final come = Curves.easeOutCubic.transform(
      ((_settle.value - 0.35) / 0.65).clamp(0.0, 1.0),
    );
    final screen = MediaQuery.sizeOf(context);
    final inset = MediaQuery.paddingOf(context);
    final back = widget.onBack;
    final scale = textGrowth(context);
    final height = _heightFor(scale < 1 ? 1 : scale);
    return Stack(
      children: [
        Positioned.fill(
          child: Opacity(
            opacity: move,
            child: const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [AppColors.hero, AppColors.hero, AppColors.paper],
                  stops: [0, 0.45, 0.78],
                ),
              ),
            ),
          ),
        ),
        SafeArea(
          child: LayoutBuilder(
            builder: (context, box) {
              final top = ((box.maxHeight - height) / 2).clamp(0.0, 1e9);
              // From the middle of the screen, where the opening drew it.
              final markY = inset.top + top + _mark / 2;
              final from = screen.height / 2 - markY;
              return SingleChildScrollView(
                child: SizedBox(
                  height: box.maxHeight < height ? height : box.maxHeight,
                  child: Stack(
                    children: [
                      _halo(move, box, top),
                      Positioned(
                        left: 0,
                        right: 0,
                        top: top,
                        child: _group(move, come, from),
                      ),
                      if (back != null)
                        Positioned(
                          left: 8,
                          top: 4,
                          child: _rise(come, _back(back)),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  /// A soft light behind the mark, on the tinted top of the page; it
  /// shows as the mark settles ([move]).
  Widget _halo(double move, BoxConstraints box, double top) => Positioned(
    left: box.maxWidth / 2 - 100,
    top: top + _mark / 2 - 100,
    child: Opacity(
      opacity: move,
      child: Container(
        width: 200,
        height: 200,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [AppColors.halo, AppColors.haloEnd],
            stops: [0, 0.68],
          ),
        ),
      ),
    ),
  );

  /// The mark and everything under it, top to bottom: the mark moves up
  /// [from] the middle and shrinks as [move] goes to 1, the rest rises
  /// in with [come].
  Widget _group(double move, double come, double from) {
    final grow = 112 / _mark;
    return Column(
      children: [
        Transform.translate(
          offset: Offset(0, from * (1 - move)),
          child: Transform.scale(
            scale: grow + (1 - grow) * move,
            // The name under it says it; the mark is not read as well.
            child: ExcludeSemantics(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(Radii.large),
                child: const AppMark(size: _mark),
              ),
            ),
          ),
        ),
        const SizedBox(height: Space.s4),
        _rise(come, _name()),
        const SizedBox(height: Space.s5),
        _rise(come, _passwordBox()),
        _rise(come, _problem()),
        _rise(come, _fingerprint()),
        const SizedBox(height: Space.s2),
        _rise(come, _forgot()),
      ],
    );
  }

  /// 返回, to the first screen.
  Widget _back(VoidCallback back) => TextButton(
    key: Keys.back,
    onPressed: widget.busy ? null : back,
    style: wordButton(AppColors.muted),
    child: const Text(Words.back),
  );

  /// [child] coming up into place as [come] goes from 0 to 1; it takes
  /// no taps until it is there.
  Widget _rise(double come, Widget child) => IgnorePointer(
    ignoring: come < 1,
    child: Opacity(
      opacity: come,
      child: Transform.translate(
        offset: Offset(0, 16 * (1 - come)),
        child: child,
      ),
    ),
  );

  Widget _name() => ConstrainedBox(
    constraints: BoxConstraints(minHeight: _nameBox),
    child: Text(
      Words.appName,
      style: TextStyle(
        fontSize: TextSize.large,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.8,
      ),
    ),
  );

  /// The box: what to do here (UX-11), then the password as dots, and the
  /// arrow that opens; a tap anywhere else on it brings the keyboard back.
  Widget _passwordBox() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: Space.s6),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: GestureDetector(
        key: Keys.typePassword,
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: _type,
        child: Container(
          constraints: const BoxConstraints(minHeight: _box),
          padding: const EdgeInsets.only(left: Space.s4),
          decoration: BoxDecoration(
            color: AppColors.group,
            borderRadius: BorderRadius.circular(Radii.large),
          ),
          child: ListenableBuilder(
            listenable: widget.password,
            builder: (context, _) {
              final typed = widget.password.text.length;
              final wrong = widget.problem != null && typed == 0;
              return Row(
                children: [
                  GlyphIcon(
                    Glyph.lock,
                    size: 18,
                    color: wrong ? AppColors.danger : AppColors.muted,
                  ),
                  const SizedBox(width: Space.s3),
                  // The password itself, typed into but not shown, over
                  // the whole of what shows it: a screen reader finds it
                  // where the box is (A56, G21).
                  Expanded(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: _box),
                      child: Stack(
                        alignment: AlignmentDirectional.centerStart,
                        children: [
                          ExcludeSemantics(
                            child: typed == 0
                                ? _placeholder(wrong)
                                : _dots(typed),
                          ),
                          Positioned.fill(child: _field()),
                        ],
                      ),
                    ),
                  ),
                  _arrow(typed > 0),
                ],
              );
            },
          ),
        ),
      ),
    ),
  );

  Widget _placeholder(bool wrong) => Text(
    LockWords.typePassword,
    style: TextStyle(
      fontSize: TextSize.title,
      color: wrong ? AppColors.danger : AppColors.muted,
    ),
  );

  /// One dot for each letter typed.
  Widget _dots(int typed) => LayoutBuilder(
    builder: (context, box) {
      final dots = typed > _most ? _most : typed;
      final slot = min(_dotSlot, box.maxWidth / dots);
      return Row(
        children: [
          for (var i = 0; i < dots; i++)
            SizedBox(
              width: slot,
              child: Center(
                child: Container(
                  width: min(11, slot * 0.6),
                  height: min(11, slot * 0.6),
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.accent,
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );

  Widget _arrow(bool ready) {
    final off = widget.busy || widget.waiting != null;
    final solid = ready && !off;
    return TapArea(
      key: UnlockView.openKey,
      label: LockWords.open,
      onTap: off ? null : _open,
      child: SizedBox.square(
        dimension: _box,
        child: Center(
          child: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: solid
                  ? solidFill(AppColors.accent)
                  : tintOf(AppColors.accent, 0.16),
              borderRadius: BorderRadius.circular(Radii.medium),
            ),
            child: Center(
              child: GlyphIcon(
                Glyph.next,
                size: 17,
                color: solid ? solidInk(AppColors.accent) : AppColors.muted,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _problem() =>
      Column(children: [_problemLine(), DiagnosticsButton(_sendable)]);

  Widget _problemLine() {
    final waiting = widget.waiting;
    final text = waiting ?? widget.problem;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: _problemBox),
      child: Center(
        child: text == null || text.isEmpty
            // Read out when it changes: a wrong password, and the wait at
            // its start and its end; the second-by-second countdown below
            // is shown but not read.
            ? Semantics(liveRegion: true, label: _said, child: const SizedBox())
            : Semantics(
                liveRegion: true,
                label: _said,
                child: ExcludeSemantics(
                  child: Text(
                    text,
                    key: waiting == null ? null : Keys.unlockWait,
                    style: const TextStyle(
                      fontSize: TextSize.small,
                      color: AppColors.danger,
                    ),
                  ),
                ),
              ),
      ),
    );
  }

  /// The fingerprint on a soft round tint; a spinner while opening.
  Widget _fingerprint() {
    final device = widget.onDevice;
    return SizedBox(
      height: _printBox,
      child: Center(
        child: widget.busy
            ? const SizedBox.square(
                dimension: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2.4,
                  color: AppColors.accent,
                ),
              )
            : device == null
            ? null
            : FingerprintButton(device),
      ),
    );
  }

  /// The arrow: opens with what was typed; with nothing typed, the
  /// keyboard comes up for it.
  void _open() {
    if (widget.password.text.isEmpty) {
      _type();
    } else {
      _submit();
    }
  }

  Widget _forgot() => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: Space.target),
    child: Center(
      child: TextButton(
        key: Keys.forgot,
        onPressed: widget.busy ? null : widget.onRecovery,
        style: wordButton(
          AppColors.muted,
          words: appFont.copyWith(fontSize: TextSize.small),
        ),
        child: const Text('忘記密碼？'),
      ),
    ),
  );

  /// The field the keyboard types into, see-through; the dots show what is
  /// in it.
  Widget _field() => Opacity(
    opacity: 0,
    // Still in the semantics tree: it is the password field to TalkBack.
    alwaysIncludeSemantics: true,
    child: Semantics(
      label: '帳本密碼',
      child: TextField(
        controller: widget.password,
        focusNode: _focus,
        obscureText: true,
        enableSuggestions: SecretKeyboard.suggestions,
        autocorrect: SecretKeyboard.autocorrect,
        enableIMEPersonalizedLearning: SecretKeyboard.personalizedLearning,
        keyboardType: SecretKeyboard.type,
        textInputAction: TextInputAction.go,
        showCursor: false,
        enableInteractiveSelection: false,
        readOnly: widget.busy || widget.waiting != null,
        onSubmitted: (_) => _submit(),
        decoration: const InputDecoration(
          border: InputBorder.none,
          constraints: BoxConstraints(minHeight: _box),
        ),
      ),
    ),
  );
}
