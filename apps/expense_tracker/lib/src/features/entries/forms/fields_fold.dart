import 'dart:async';

import 'package:flutter/material.dart';

import 'package:design/glyphs.dart';
import 'package:design/shape.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/motion.dart';

import '../../../core/messages/shell_messages.dart';

/// Fields that fold away: [closed] says what is in them, on the pill at
/// the form's foot ([FoldPill], keyed [headingKey]) whose tap opens or
/// closes them ([onToggle]); [body] shows while [open], brought into sight
/// as it opens. While [viewing] an entry there is nothing to open or
/// close: [body] shows.
class FieldsFold extends StatefulWidget {
  const FieldsFold({
    super.key,
    this.headingKey,
    required this.closed,
    this.brief = ShellWords.more,
    required this.open,
    required this.viewing,
    required this.onToggle,
    required this.body,
  });

  final Key? headingKey;
  final String closed;

  /// What the pill says in place of [closed] with large words, which leave
  /// it room for no more.
  final String brief;
  final bool open;
  final bool viewing;
  final VoidCallback onToggle;
  final List<Widget> body;

  @override
  State<FieldsFold> createState() => _FieldsFoldState();
}

class _FieldsFoldState extends State<FieldsFold> {
  @override
  void didUpdateWidget(FieldsFold old) {
    super.didUpdateWidget(old);
    if (widget.open && !old.open && MediaQuery.disableAnimationsOf(context)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _show());
    }
  }

  /// Scrolls the fields into sight once they have opened: the pill is at
  /// the foot of the form, and they open above it.
  void _show() {
    if (!mounted || !widget.open) return;
    unawaited(
      Scrollable.maybeOf(context)?.position.ensureVisible(
        context.findRenderObject()!,
        alignment: 1,
        duration: Motion.of(context, Motion.short4),
        curve: Curves.easeOut,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final body = Padding(
      padding: const EdgeInsets.only(top: Space.s1),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: widget.body,
      ),
    );
    if (widget.viewing) return body;
    return MotionSize(
      duration: Motion.short4,
      curve: Curves.easeOut,
      alignment: Alignment.topCenter,
      onEnd: _show,
      child: widget.open && widget.body.isNotEmpty
          ? body
          : const SizedBox(width: double.infinity),
    );
  }
}

/// The pill that opens [fold], at the foot of a form: what is in it or can
/// be, on one line, and an arrow, up while it is open; pressed anywhere in
/// 48 dp.
class FoldPill extends StatelessWidget {
  const FoldPill(this.fold, {super.key});

  final FieldsFold fold;

  @override
  Widget build(BuildContext context) => InkWell(
    key: fold.headingKey,
    borderRadius: BorderRadius.circular(Radii.medium),
    onTap: fold.onToggle,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: Space.target),
      child: Center(
        child: Container(
          constraints: const BoxConstraints(minHeight: Controls.button),
          padding: const EdgeInsets.symmetric(
            horizontal: Space.s3,
            vertical: Space.half,
          ),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(Radii.medium),
          ),
          child: Row(
            children: [
              const GlyphIcon(Glyph.note, size: 16, color: AppColors.muted),
              const SizedBox(width: Space.s2),
              Expanded(
                child: Text(
                  largeText(context) ? fold.brief : fold.closed,
                  semanticsLabel: fold.closed,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: TextSize.body,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
              ),
              const SizedBox(width: Space.s1),
              RotatedBox(
                quarterTurns: fold.open ? 3 : 1,
                child: const GlyphIcon(
                  Glyph.next,
                  size: 14,
                  color: AppColors.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
