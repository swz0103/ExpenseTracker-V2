import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../model/notice_access.dart';
import '../model/words.dart';
import 'quiet_row.dart';

/// Says what is read of the phone's notices and where it goes, before the
/// phone's own settings, the one place it is turned on, are opened.
Future<void> showNoticeAccess(BuildContext context, NoticeAccess access) =>
    showSheet<void>(
      context,
      capHeight: true,
      (_) => NoticeAccessSheet(access: access),
    );

class NoticeAccessSheet extends StatefulWidget {
  const NoticeAccessSheet({super.key, required this.access});

  final NoticeAccess access;

  @override
  State<NoticeAccessSheet> createState() => _NoticeAccessSheetState();
}

class _NoticeAccessSheetState extends State<NoticeAccessSheet> {
  var _stuck = false;

  Widget _fact(Glyph glyph, String text) => Padding(
    padding: const EdgeInsets.only(bottom: Space.s3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GlyphIcon(glyph, size: 18, color: AppColors.accent),
        const SizedBox(width: Space.s3),
        Expanded(child: Text(text)),
      ],
    ),
  );

  void _open() {
    Navigator.of(context).pop();
    widget.access.openSettings().ignore();
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s5),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: const Text(
            CaptureWords.access,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: TextSize.heading,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(height: Space.s4),
        _fact(Glyph.card, CaptureWords.accessReads),
        _fact(Glyph.eyeOff, CaptureWords.accessRest),
        _fact(Glyph.shield, CaptureWords.accessHere),
        const SizedBox(height: Space.s1),
        FilledButton(
          onPressed: _open,
          style: solidButton(
            AppColors.accent,
            minimumSize: const Size.fromHeight(Controls.row),
          ),
          child: Text(
            widget.access.on ? CaptureWords.turnOff : CaptureWords.turnOn,
          ),
        ),
        if (!widget.access.on)
          _stuck
              ? const Padding(
                  padding: EdgeInsets.only(top: Space.s3),
                  child: Text(CaptureWords.stuckHow, style: mutedSmall),
                )
              : QuietRow(
                  label: CaptureWords.stuck,
                  value: '',
                  onTap: () => setState(() => _stuck = true),
                ),
      ],
    ),
  );
}
