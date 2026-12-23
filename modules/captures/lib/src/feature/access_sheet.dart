import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:flutter/material.dart';

import '../model/notice_access.dart';
import '../model/words.dart';
import 'reading_sheet.dart';

/// Says what is read of the phone's notices and where it goes, before the
/// phone's own settings, the one place it is turned on, are opened.
Future<void> showNoticeAccess(BuildContext context, NoticeAccess access) =>
    showSheet<void>(
      context,
      capHeight: true,
      (_) => NoticeAccessSheet(access: access),
    );

class NoticeAccessSheet extends StatelessWidget {
  const NoticeAccessSheet({super.key, required this.access});

  final NoticeAccess access;

  @override
  Widget build(BuildContext context) => ReadingSheet(
    title: CaptureWords.access,
    facts: const [
      (Glyph.card, CaptureWords.accessReads),
      (Glyph.eyeOff, CaptureWords.accessRest),
      (Glyph.shield, CaptureWords.accessHere),
    ],
    action: access.on ? CaptureWords.turnOff : CaptureWords.turnOn,
    onAction: () {
      Navigator.of(context).pop();
      access.openSettings().ignore();
    },
    question: access.on
        ? null
        : (ask: CaptureWords.stuck, answer: CaptureWords.stuckHow),
  );
}
