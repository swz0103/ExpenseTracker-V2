import 'package:flutter/material.dart';

import 'controls.dart';
import 'glyphs.dart';
import 'theme.dart';
import 'shape.dart';
import 'spacing.dart';
import 'words/words.dart';

/// How the keyboard treats a secret typed into any field: no
/// autocorrect, no suggestions, nothing learned into its personal
/// dictionary (which some keyboards sync to the cloud), and the password
/// layout. The one place these are set: [PasswordField] and the lock
/// screen's field both take them.
abstract final class SecretKeyboard {
  static const type = TextInputType.visiblePassword;
  static const autocorrect = false;
  static const suggestions = false;
  static const personalizedLearning = false;
}

/// The one look of a place to type a secret (2026-12-25): one grey box, its
/// [label] small at the top, the [field] under it, [trailing] such as the
/// eye inside at the right, and a [foot] along the bottom when there is
/// more to say or do.
class SecretBox extends StatelessWidget {
  const SecretBox({
    super.key,
    this.label,
    required this.field,
    this.trailing,
    this.foot,
  });

  /// None where the [field] says itself what it is, as a code's groups do;
  /// with one, the field is set out by [underLabel].
  final String? label;
  final Widget field;
  final Widget? trailing;
  final Widget? foot;

  /// The words typed in the box, and the place left for them.
  static const typed = TextStyle(
    fontSize: TextSize.heading,
    color: AppColors.ink,
  );

  /// How a field of one line lies in a box with a label: over all of it,
  /// the words under the label, so it is pressed anywhere in the box.
  static InputDecoration underLabel(BuildContext context) => InputDecoration(
    border: InputBorder.none,
    isDense: true,
    contentPadding: EdgeInsets.only(
      top: Space.s2 + drawnSize(context, TextSize.caption) * _labelLine,
      bottom: Space.s2,
    ),
  );

  static const _labelLine = 1.4;

  @override
  Widget build(BuildContext context) {
    final label = this.label;
    return Container(
      constraints: const BoxConstraints(minHeight: 54),
      padding: const EdgeInsets.only(left: Space.s4),
      decoration: BoxDecoration(
        color: AppColors.group,
        borderRadius: BorderRadius.circular(Radii.large),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Stack(
                  children: [
                    Padding(
                      padding: EdgeInsets.symmetric(
                        vertical: label == null ? Space.s2 : 0,
                      ),
                      child: field,
                    ),
                    if (label != null)
                      Positioned(
                        top: Space.s2,
                        left: 0,
                        right: 0,
                        // Read once, as the field's own name.
                        child: IgnorePointer(
                          child: ExcludeSemantics(
                            child: Text(
                              label,
                              style: mutedCaption.copyWith(height: _labelLine),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              trailing ?? const SizedBox(width: Space.s4),
            ],
          ),
          ?foot,
        ],
      ),
    );
  }
}

/// The eye of a [SecretBox]: shows what is typed, or hides it again.
class SecretEye extends StatelessWidget {
  const SecretEye({
    super.key,
    required this.shown,
    required this.onTap,
    this.what = Words.password,
  });

  final bool shown;
  final VoidCallback onTap;
  final String what;

  @override
  Widget build(BuildContext context) => TapArea(
    label: '${shown ? '隱藏' : '顯示'}$what',
    selected: shown,
    onTap: onTap,
    child: SizedBox.square(
      dimension: Space.target,
      child: Center(
        child: GlyphIcon(
          shown ? Glyph.eyeOff : Glyph.eye,
          size: 20,
          color: shown ? AppColors.accent : AppColors.muted,
        ),
      ),
    ),
  );
}

/// A field for a password, a backup passphrase or a backup's path, in a
/// [SecretBox] named [hint], set up as [SecretKeyboard] says, so the
/// keyboard neither changes what is typed nor learns it. The words are
/// hidden unless [hidden] is off, as for a file path; hidden words have an
/// eye at the right to show them while typing, and to hide them again.
class PasswordField extends StatefulWidget {
  const PasswordField({
    super.key,
    required this.controller,
    required this.hint,
    this.hidden = true,
    this.onSubmitted,
    this.onChanged,
    this.enabled = true,
  });

  /// Whether it can be typed into; not while the lock screen makes the
  /// person wait.
  final bool enabled;

  final TextEditingController controller;
  final String hint;
  final bool hidden;

  /// What the keyboard's done key does; none leaves it to move on.
  final VoidCallback? onSubmitted;

  /// The person typed or deleted something.
  final VoidCallback? onChanged;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  /// Shown by the eye, until it is pressed again.
  var _shown = false;

  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hidden = widget.hidden;
    final submit = widget.onSubmitted;
    return GestureDetector(
      // Anywhere on the box, not its line alone.
      onTap: _focus.requestFocus,
      excludeFromSemantics: true,
      child: SecretBox(
        label: widget.hint,
        field: Semantics(
          label: widget.hint,
          child: TextField(
            controller: widget.controller,
            focusNode: _focus,
            enabled: widget.enabled,
            obscureText: hidden && !_shown,
            autocorrect: SecretKeyboard.autocorrect,
            enableSuggestions: SecretKeyboard.suggestions,
            enableIMEPersonalizedLearning: SecretKeyboard.personalizedLearning,
            keyboardType: SecretKeyboard.type,
            onSubmitted: submit == null ? null : (_) => submit(),
            onChanged: (_) => widget.onChanged?.call(),
            style: hidden && !_shown
                ? SecretBox.typed.copyWith(letterSpacing: 2)
                : SecretBox.typed,
            decoration: SecretBox.underLabel(context),
          ),
        ),
        trailing: hidden
            ? SecretEye(
                shown: _shown,
                onTap: () => setState(() => _shown = !_shown),
              )
            : null,
      ),
    );
  }
}
