import 'package:flutter/material.dart';

import 'components/button_face.dart';
import 'keys.dart';
import 'components/colours.dart';
import 'components/one_line.dart';
import 'components/panels.dart';
import 'theme.dart';
import 'shape.dart';
import 'spacing.dart';
import 'words/words.dart';

// The panels in the middle of the screen that ask or tell: one
// frame, one block of a short title with what it means under it, and one
// kind of choice along the bottom. No screen opens a dialog of its own (a
// rule in app_design_syntax_test): it asks through [confirm], [askText] or
// [tell], or puts its own words in a [DialogBlock] or a [DialogFrame].

/// The one look of a panel in the middle of the screen: on paper, with
/// round corners, close to the edges of the phone, so a title of nine
/// characters keeps one line on a 320 dp phone with the text a third
/// larger.
class DialogFrame extends StatelessWidget {
  const DialogFrame({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: AppColors.dialog,
    insetPadding: const EdgeInsets.symmetric(
      horizontal: Space.s4,
      vertical: Space.s6,
    ),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(Radii.extraLarge),
    ),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(
        Space.s5,
        Space.s6,
        Space.s5,
        Space.s5,
      ),
      child: child,
    ),
  );
}

/// One line of a [DialogBlock]'s list: what it is, how many or how much,
/// and what more there is to say of it under them.
typedef DialogFact = ({String label, String value, String? detail});

/// A short [title], what it means in [body] under it, [facts] as a list,
/// a last [note], then [content] (a field to type in), and [choices] along
/// the bottom: two side by side, more one above another. The words start
/// at the left, as centred lines of different lengths are hard to follow
/// (2026-12-25). They scroll when they do not fit (a long body, a big text
/// size); the choices stay in view under them.
class DialogBlock extends StatelessWidget {
  const DialogBlock({
    super.key,
    required this.title,
    this.body,
    this.facts = const [],
    this.note,
    this.content,
    required this.choices,
  });

  final String title;
  final String? body;
  final List<DialogFact> facts;
  final String? note;
  final Widget? content;
  final List<DialogChoice> choices;

  @override
  Widget build(BuildContext context) => DialogFrame(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: TextSize.heading,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (body case final body?) ...[
                  const SizedBox(height: Space.s2),
                  Text(body, style: mutedBody),
                ],
                if (facts.isNotEmpty) ...[
                  const SizedBox(height: Space.s3),
                  _Facts(facts),
                ],
                if (note case final note?) ...[
                  const SizedBox(height: Space.s3),
                  Text(note, style: mutedSmall),
                ],
                if (content case final content?) ...[
                  const SizedBox(height: Space.s4),
                  content,
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: Space.s5),
        if (choices.length <= 2)
          Row(
            children: [
              for (final (i, choice) in choices.indexed) ...[
                if (i > 0) const SizedBox(width: Space.s3),
                Expanded(child: choice),
              ],
            ],
          )
        else
          for (final (i, choice) in choices.indexed) ...[
            if (i > 0) const SizedBox(height: Space.s2),
            choice,
          ],
      ],
    ),
  );
}

/// [DialogBlock.facts]: each name with its figure at the right end, and its
/// detail under them.
class _Facts extends StatelessWidget {
  const _Facts(this.facts);

  final List<DialogFact> facts;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(
      horizontal: Space.s3,
      vertical: Space.s2,
    ),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(Radii.large),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final fact in facts)
          MergeSemantics(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: Space.s1),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          fact.label,
                          style: const TextStyle(
                            fontSize: TextSize.body,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: Space.s2),
                      Text(
                        fact.value,
                        style: const TextStyle(
                          fontSize: TextSize.body,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  if (fact.detail case final detail?)
                    KeepFigures(child: Text(detail, style: mutedSmall)),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}

/// How a [DialogChoice] reads: grey beside the others, the one that goes
/// ahead, or one that cannot be taken back (停止, 刪除…) in red.
enum ChoiceTone { plain, main, danger }

/// One choice along the bottom of a [DialogBlock]: a wide button, grey,
/// or a deep tint with its own colour's words for [ChoiceTone.main] and
/// [ChoiceTone.danger]; greyed out while [onTap] is null.
class DialogChoice extends StatelessWidget {
  const DialogChoice(
    this.label, {
    super.key,
    required this.onTap,
    this.tone = ChoiceTone.plain,
  });

  final String label;
  final VoidCallback? onTap;
  final ChoiceTone tone;

  @override
  Widget build(BuildContext context) {
    final mark = switch (tone) {
      ChoiceTone.plain => null,
      ChoiceTone.main => AppColors.accent,
      ChoiceTone.danger => AppColors.danger,
    };
    final off = onTap == null;
    return ButtonFace(
      color: off
          ? AppColors.surface
          : mark == null
          ? PressColors.choice
          : solidFill(mark),
      onTap: onTap,
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: TextSize.title,
          fontWeight: FontWeight.w800,
          color: off
              ? AppColors.muted
              : mark == null
              ? AppColors.ink
              : solidInk(mark),
        ),
      ),
    );
  }
}

/// Asks to go ahead with something that cannot be taken back easily: a
/// short [title], [body] under it saying what happens when given, what it
/// is about as [facts] with a [note] under them, and [cancel] (取消) beside
/// [action], red when [danger].
Future<bool> confirm(
  BuildContext context,
  String title,
  String action, {
  bool danger = false,
  String? body,
  List<DialogFact> facts = const [],
  String? note,
  String cancel = Words.cancel,
}) async {
  final ok = await showPanel<bool>(
    context,
    (context) => DialogBlock(
      title: title,
      body: body,
      facts: facts,
      note: note,
      choices: [
        DialogChoice(
          cancel,
          key: Keys.confirmCancel,
          onTap: () => Navigator.of(context).pop(false),
        ),
        DialogChoice(
          action,
          key: Keys.confirm,
          tone: danger ? ChoiceTone.danger : ChoiceTone.main,
          onTap: () => Navigator.of(context).pop(true),
        ),
      ],
    ),
  );
  return ok == true;
}

/// Asks to go ahead with something that changes the whole book and cannot
/// be taken back (confirmation level 3), such as clearing the book or
/// putting a backup in its place: a short [title], [body] saying what is
/// lost (how many records, when it was last backed up), and a field where
/// [word] must be typed before the red [action] can be pressed.
Future<bool> confirmByTyping(
  BuildContext context,
  String title,
  String action, {
  required String body,
  required String word,
}) async {
  final ok = await showPanel<bool>(
    context,
    (context) =>
        _TypedConfirm(title: title, body: body, word: word, action: action),
  );
  return ok == true;
}

/// [confirmByTyping]'s panel; it owns its text controller.
class _TypedConfirm extends StatefulWidget {
  const _TypedConfirm({
    required this.title,
    required this.body,
    required this.word,
    required this.action,
  });

  final String title;
  final String body;
  final String word;
  final String action;

  @override
  State<_TypedConfirm> createState() => _TypedConfirmState();
}

class _TypedConfirmState extends State<_TypedConfirm> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _typed => _controller.text.trim() == widget.word;

  @override
  Widget build(BuildContext context) => DialogBlock(
    title: widget.title,
    body: widget.body,
    content: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(Words.typeToGoAhead(widget.word), style: mutedSmall),
        const SizedBox(height: Space.s2),
        TextField(
          key: Keys.askedText,
          controller: _controller,
          autofocus: true,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: widget.word,
            filled: true,
            fillColor: AppColors.surface,
            constraints: const BoxConstraints(minHeight: Space.target),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(Radii.large),
              borderSide: BorderSide.none,
            ),
          ),
        ),
      ],
    ),
    choices: [
      DialogChoice(
        Words.cancel,
        key: Keys.confirmCancel,
        onTap: () => Navigator.of(context).pop(false),
      ),
      DialogChoice(
        widget.action,
        key: Keys.confirm,
        tone: ChoiceTone.danger,
        onTap: _typed ? () => Navigator.of(context).pop(true) : null,
      ),
    ],
  );
}

/// Tells [title] and, under it, [body], with one [Words.gotIt] to close.
Future<void> tell(BuildContext context, String title, String body) =>
    showPanel<void>(
      context,
      (context) => DialogBlock(
        title: title,
        body: body,
        choices: [
          DialogChoice(
            Words.gotIt,
            key: Keys.confirm,
            tone: ChoiceTone.main,
            onTap: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );

/// Asks which one of [items] under a short [title]: each a wide row
/// named by [label], [detail] under it when given, the words scrolling
/// when there are many, and 取消 under them; null when none is chosen.
Future<T?> chooseOne<T>(
  BuildContext context,
  List<T> items, {
  required String title,
  required String Function(T item) label,
  String Function(T item)? detail,
}) => showPanel<T>(
  context,
  (context) => DialogBlock(
    title: title,
    content: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, item) in items.indexed) ...[
          if (i > 0) const SizedBox(height: Space.s2),
          _ItemChoice(
            key: Keys.choice(i),
            label: label(item),
            detail: detail?.call(item),
            onTap: () => Navigator.of(context).pop(item),
          ),
        ],
      ],
    ),
    choices: [
      DialogChoice(
        Words.cancel,
        key: Keys.confirmCancel,
        onTap: () => Navigator.of(context).pop(),
      ),
    ],
  ),
);

/// One item [chooseOne] offers: its [label] and, under it, [detail], on
/// the grey of a [DialogChoice].
class _ItemChoice extends StatelessWidget {
  const _ItemChoice({
    super.key,
    required this.label,
    required this.detail,
    required this.onTap,
  });

  final String label;
  final String? detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: PressColors.choice,
    borderRadius: BorderRadius.circular(Radii.large),
    child: InkWell(
      borderRadius: BorderRadius.circular(Radii.large),
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: Space.target),
        padding: const EdgeInsets.symmetric(
          horizontal: Space.s4,
          vertical: Space.s2,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: TextSize.body,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (detail case final detail?)
              Text(
                detail,
                style: mutedSmall.copyWith(color: PressColors.quiet),
              ),
          ],
        ),
      ),
    ),
  );
}

/// Asks for a line of text under a short [title], [body] saying what it
/// is for when given; null when cancelled or left empty. 取消 and 完成, as
/// [confirm]'s, and the keyboard's own done too. [keyboard] is the
/// keyboard shown, such as one for a number.
Future<String?> askText(
  BuildContext context,
  String title, {
  String initial = '',
  String? body,
  TextInputType? keyboard,
}) async {
  final text = await showPanel<String>(
    context,
    (context) => _TextDialog(
      title: title,
      body: body,
      initial: initial,
      keyboard: keyboard,
    ),
  );
  final trimmed = text?.trim() ?? '';
  return trimmed.isEmpty ? null : trimmed;
}

/// [askText]'s panel. It owns its text controller, so the controller
/// lives until the panel has finished closing, not only until it pops.
class _TextDialog extends StatefulWidget {
  const _TextDialog({
    required this.title,
    required this.body,
    required this.initial,
    this.keyboard,
  });

  final String title;
  final String? body;
  final String initial;
  final TextInputType? keyboard;

  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _done() => Navigator.of(context).pop(_controller.text);

  @override
  Widget build(BuildContext context) => DialogBlock(
    title: widget.title,
    body: widget.body,
    content: TextField(
      key: Keys.askedText,
      controller: _controller,
      autofocus: true,
      keyboardType: widget.keyboard,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => _done(),
      decoration: InputDecoration(
        filled: true,
        fillColor: AppColors.surface,
        constraints: const BoxConstraints(minHeight: Space.target),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Radii.large),
          borderSide: BorderSide.none,
        ),
      ),
    ),
    choices: [
      DialogChoice(
        Words.cancel,
        key: Keys.confirmCancel,
        onTap: () => Navigator.of(context).pop(),
      ),
      DialogChoice(
        Words.done,
        key: Keys.confirm,
        tone: ChoiceTone.main,
        onTap: _done,
      ),
    ],
  );
}

/// Shows [image] over the page, to pinch and zoom; a tap closes it.
Future<void> showImage(
  BuildContext context,
  ImageProvider image, {
  required String label,
}) => showDialog<void>(
  context: context,
  builder: (context) => Dialog(
    insetPadding: const EdgeInsets.all(Space.s3),
    clipBehavior: Clip.antiAlias,
    // Said as it opens, and what a tap does.
    child: Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: label,
      child: GestureDetector(
        onTap: () => Navigator.of(context).pop(),
        excludeFromSemantics: true,
        child: InteractiveViewer(
          maxScale: 5,
          child: Semantics(
            image: true,
            label: label,
            onTapHint: MaterialLocalizations.of(context)
                .modalBarrierDismissLabel,
            onTap: () => Navigator.of(context).pop(),
            child: ExcludeSemantics(
              child: Image(image: image, fit: BoxFit.contain),
            ),
          ),
        ),
      ),
    ),
  ),
);
