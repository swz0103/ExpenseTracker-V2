import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/haptics.dart';
import 'package:design/motion.dart';
import 'package:design/settings_colors.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';

import 'about_licenses.dart';
import 'about_privacy.dart';

/// 關於 › 開源授權: the app's own notice and every component the build
/// carries, by kind of license ([LicensesPage]).
Future<void> showLicenses(BuildContext context) =>
    openFullScreen<void>(context, (_) => const LicensesPage());

/// 關於 › 資料與隱私: docs/privacy.md, shortened ([PrivacyPage]).
Future<void> showPrivacy(BuildContext context) =>
    openFullScreen<void>(context, (_) => const PrivacyPage());

/// A page of 關於 over the whole screen: its [title], and [children] under
/// it.
class LegalPage extends StatelessWidget {
  const LegalPage({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.paper,
    body: SafeArea(
      child: HeadedList(
        padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s6),
        header: CenterHeader(title, onBack: () => Navigator.of(context).pop()),
        children: children,
      ),
    ),
  );
}

/// The card at the top of a [LegalPage]: what it comes to, in a line and
/// one under it, beside [mark].
class LegalHero extends StatelessWidget {
  const LegalHero({
    super.key,
    required this.mark,
    required this.title,
    required this.detail,
  });

  final Widget mark;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) => ColorCard(
    color: SettingsColors.main,
    amount: 0.2,
    child: Row(
      children: [
        mark,
        const SizedBox(width: Space.s4),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: TextSize.heading,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: Space.s1),
              Text(detail, style: mutedSmall),
            ],
          ),
        ),
      ],
    ),
  );
}

/// A line that opens under itself: [glyph], [title] over [detail], and,
/// once tapped, [child]; another tap folds it again.
class FoldRow extends StatefulWidget {
  const FoldRow({
    super.key,
    this.glyph,
    required this.title,
    required this.detail,
    required this.child,
  });

  final Glyph? glyph;
  final String title;
  final String detail;

  /// Built only while it is open.
  final Widget Function(BuildContext context) child;

  @override
  State<FoldRow> createState() => _FoldRowState();
}

class _FoldRowState extends State<FoldRow> {
  var _open = false;

  void _toggle() {
    Haptics.selection();
    setState(() => _open = !_open);
  }

  @override
  Widget build(BuildContext context) {
    final time = Motion.of(context, Motion.short4);
    return MotionSize(
      duration: Motion.short4,
      curve: Curves.easeOut,
      alignment: Alignment.topCenter,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: _open,
            onTap: _toggle,
            label: '${widget.title}，${widget.detail}',
            excludeSemantics: true,
            child: InkWell(
              onTap: _toggle,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: Space.target),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Space.s3,
                    vertical: Space.s2,
                  ),
                  child: Row(
                    children: [
                      if (widget.glyph case final glyph?) ...[
                        TintedIcon(
                          glyph,
                          SettingsColors.about,
                          size: IconTile.small,
                        ),
                        const SizedBox(width: Space.s3),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.title,
                              style: const TextStyle(
                                fontSize: TextSize.body,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(widget.detail, style: mutedSmall),
                          ],
                        ),
                      ),
                      const SizedBox(width: Space.s2),
                      AnimatedRotation(
                        turns: _open ? 0.25 : 0,
                        duration: time,
                        child: const GlyphIcon(
                          Glyph.next,
                          size: 16,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (_open) widget.child(context),
        ],
      ),
    );
  }
}

/// A quiet button under a [LegalPage]'s cards that copies [link], and says
/// [copied].
class CopyLink extends StatelessWidget {
  const CopyLink(
    this.label, {
    super.key,
    required this.link,
    required this.copied,
  });

  final String label;
  final String link;
  final String copied;

  @override
  Widget build(BuildContext context) => PanelButton(
    label,
    onTap: () async {
      await Clipboard.setData(ClipboardData(text: link));
      if (context.mounted) showNote(context, copied);
    },
  );
}
