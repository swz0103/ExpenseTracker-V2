import 'package:flutter/material.dart';

import 'package:design/sizes.dart';
import 'package:design/words/words.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';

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

/// The foot of the entry form: [discard] (刪除 or 暫存) in words, 退款
/// when [onRefund] is given, 取消 while it is being written ([cancel],
/// D83), and the main button, [action] in [actionColor]; none without
/// [onAction], where the keypad's ✓ under it does that (記一筆, 2026-12-21).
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
    this.cancel = false,
  });

  final bool cancel;

  final String discard;
  final Color discardColor;
  final VoidCallback onDiscard;
  final VoidCallback? onRefund;
  final String action;
  final Color actionColor;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final main = onAction != null;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        Space.s3,
        main ? Space.s2 : 0,
        Space.s5,
        main ? Space.s4 : 0,
      ),
      // With 取消 as well and the text grown large, the words take a row
      // of their own over the main button, which would not fit beside
      // them on a narrow phone.
      child: !main
          ? Row(children: _words())
          : cancel && textGrowth(context) > 1.3
          ? Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: _words()),
                const SizedBox(height: Space.s2),
                _main(),
              ],
            )
          : Row(
              children: [
                ..._words(),
                const SizedBox(width: Space.s2),
                Expanded(child: _main()),
              ],
            ),
    );
  }

  List<Widget> _words() {
    final refund = onRefund;
    return [
      TextButton(
        key: Keys.discard,
        onPressed: onDiscard,
        style: wordButton(
          discardColor,
          minimumSize: Size(Controls.wordWidth, Controls.button),
        ),
        child: Text(discard),
      ),
      if (refund != null)
        TextButton(
          onPressed: refund,
          style: wordButton(
            AppColors.positive,
            minimumSize: Size(Controls.wordWidth, Controls.button),
          ),
          child: const Text(Words.refund),
        ),
      if (cancel) const CancelButton(word: true),
    ];
  }

  Widget _main() => FilledButton(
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
  );
}
