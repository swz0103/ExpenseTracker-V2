import 'package:flutter/material.dart';

import 'package:design/sizes.dart';
import 'package:design/words/words.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';

import '../../../core/messages/compose_messages.dart';
import 'compose_widgets.dart';

/// A choice opened inside the sheet in place of the form: [title] with
/// the arrow back on its left, and [body] under it, scrolling. Going back
/// with the system's back gesture closes it too ([onBack]), not the
/// sheet.
class SubpageFrame extends StatelessWidget {
  const SubpageFrame({
    super.key,
    required this.title,
    required this.onBack,
    required this.body,
  });

  final String title;
  final VoidCallback onBack;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) onBack();
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.s2),
            child: SubpageHeader(title: title, onBack: onBack),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                Space.s4,
                Space.s3,
                Space.s4,
                Space.s4,
              ),
              child: body,
            ),
          ),
        ],
      ),
    );
  }
}

/// What a form's tabs do not say, as small tags under its top row: 編輯中,
/// 退款.
class FormMarks extends StatelessWidget {
  const FormMarks(this.marks, {super.key});

  final List<(String, Color)> marks;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Space.s1, right: Space.s2),
    child: Wrap(
      alignment: WrapAlignment.center,
      spacing: 6,
      children: [
        for (final (label, color) in marks)
          Pill(label, color: color, tinted: true),
      ],
    ),
  );
}

/// Said where 全部清掉 was just pressed, with 復原 beside it: a note at the
/// foot of the screen would sit under the sheet. It stays until something
/// else is written.
class ClearedRow extends StatelessWidget {
  const ClearedRow({super.key, required this.onPutBack});

  final VoidCallback onPutBack;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: Space.s5),
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            liveRegion: true,
            child: const Text(clearedWords, style: mutedSmall),
          ),
        ),
        SmallLink(Words.undo, onPutBack, key: Keys.putBackCleared),
      ],
    ),
  );
}

/// The foot of an entry looked at: [discard] (刪除) in words, 退款 when
/// [onRefund] is given, and the main button, [action] in [actionColor].
/// While it is written the foot is `FormFoot`.
class FormFooter extends StatelessWidget {
  const FormFooter({
    super.key,
    required this.discard,
    required this.discardColor,
    required this.onDiscard,
    required this.onRefund,
    required this.action,
    required this.actionColor,
    required this.onAction,
  });

  final String discard;
  final Color discardColor;
  final VoidCallback onDiscard;
  final VoidCallback? onRefund;
  final String action;
  final Color actionColor;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(Space.s3, Space.s2, Space.s5, Space.s4),
    child: Row(
      children: [
        TextButton(
          key: Keys.discard,
          onPressed: onDiscard,
          style: _word(discardColor),
          child: Text(discard),
        ),
        if (onRefund case final refund?)
          TextButton(
            onPressed: refund,
            style: _word(AppColors.positive),
            child: const Text(Words.refund),
          ),
        const SizedBox(width: Space.s2),
        Expanded(
          child: FilledButton(
            onPressed: onAction,
            key: Keys.save,
            style: solidButton(
              actionColor,
              words: appFont.copyWith(
                fontSize: TextSize.title,
                fontWeight: FontWeight.w700,
              ),
            ),
            child: Text(action),
          ),
        ),
      ],
    ),
  );

  static ButtonStyle _word(Color ink) => wordButton(
    ink,
    minimumSize: const Size(Controls.wordWidth, Controls.button),
  );
}
