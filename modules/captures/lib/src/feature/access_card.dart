import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/setting_topic.dart';
import 'package:design/settings_colors.dart';
import 'package:design/spacing.dart';
import 'package:flutter/material.dart';

import '../model/mail_access.dart';
import '../model/notice_access.dart';
import '../model/words.dart';
import 'access_sheet.dart';
import 'captures_looks.dart';
import 'mail_sheet.dart';

/// 讀刷卡通知 on 設定 › 匯入與匯出: whether it is on, and the sheet that
/// says what is read before the phone's own settings are opened. Nothing
/// where the phone cannot be asked.
class AccessCard extends StatelessWidget {
  const AccessCard({super.key, required this.access});

  final NoticeAccess access;

  static const topics = [
    SettingTopic(CaptureWords.access, words: CaptureWords.accessTopics),
  ];

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: changesOf(access.addListener, access.removeListener),
    builder: (context, _) => !access.offered
        ? const SizedBox.shrink()
        : _Card(
            topic: topics.first,
            glyph: Glyph.inbox,
            detail: access.on ? CaptureWords.accessOn : CaptureWords.accessOff,
            onTap: () => showNoticeAccess(context, access),
          ),
  );
}

/// 從 Gmail 帶入, under it: whether it is on, what went wrong the last
/// time, and the sheet that says what is read before Google asks.
class MailCard extends StatelessWidget {
  const MailCard({super.key, required this.mail});

  final MailAccess mail;

  static const topics = [
    SettingTopic(CaptureWords.mail, words: CaptureWords.mailTopics),
  ];

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: changesOf(mail.addListener, mail.removeListener),
    builder: (context, _) => !mail.offered
        ? const SizedBox.shrink()
        : _Card(
            topic: topics.first,
            glyph: Glyph.mail,
            detail: switch (mail) {
              MailAccess(busy: true) => CaptureWords.mailBusy,
              MailAccess(on: true, :final problem?) => problem,
              MailAccess(on: true) => CaptureWords.accessOn,
              _ => CaptureWords.accessOff,
            },
            onTap: () => showMailAccess(context, mail),
          ),
  );
}

class _Card extends StatelessWidget {
  const _Card({
    required this.topic,
    required this.glyph,
    required this.detail,
    required this.onTap,
  });

  final SettingTopic topic;
  final Glyph glyph;
  final String detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    // Apart from the card above it, which another module may add.
    padding: const EdgeInsets.only(top: Space.s3),
    child: SettingCard(
      topic: topic,
      glyph: glyph,
      color: SettingsColors.importExport,
      title: topic.name,
      detail: detail,
      onTap: onTap,
    ),
  );
}
