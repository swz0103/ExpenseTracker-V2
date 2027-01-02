import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/setting_topic.dart';
import 'package:design/settings_colors.dart';
import 'package:design/spacing.dart';
import 'package:flutter/material.dart';

import '../model/capture_sources.dart';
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
              MailAccess(on: true, bill: MailLock.wrong) =>
                CaptureWords.billCardWrong,
              MailAccess(on: true, tradesOn: true, trades: MailLock.wrong) =>
                CaptureWords.statementsCardWrong,
              MailAccess(on: true, tradesOn: true, trades: MailLock.shut) =>
                CaptureWords.statementsCard,
              MailAccess(on: true, bill: MailLock.shut) =>
                CaptureWords.billCard,
              MailAccess(on: true) => CaptureWords.accessOn,
              _ => CaptureWords.accessOff,
            },
            onTap: () => showMailAccess(context, mail),
          ),
  );
}

/// 刷卡自動入帳, under both: a switch. Nothing where neither can be read.
class SelfBookingCard extends StatelessWidget {
  const SelfBookingCard({super.key, required this.sources});

  final CaptureSources sources;

  static const topics = [
    SettingTopic(
      CaptureWords.selfBooking,
      words: CaptureWords.selfBookingTopics,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final CaptureSources(:notices, :mail, :booking) = sources;
    return ListenableBuilder(
      listenable: Listenable.merge([
        changesOf(notices.addListener, notices.removeListener),
        changesOf(mail.addListener, mail.removeListener),
        changesOf(booking.addListener, booking.removeListener),
      ]),
      builder: (context, _) => !sources.offered
          ? const SizedBox.shrink()
          : _Card(
              topic: topics.first,
              glyph: Glyph.bolt,
              detail: CaptureWords.selfBookingWhich,
              value: booking.on,
              onChanged: (on) => booking.turn(on: on),
              onTap: () => booking.turn(on: !booking.on),
            ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({
    required this.topic,
    required this.glyph,
    required this.detail,
    required this.onTap,
    this.value,
    this.onChanged,
  });

  final SettingTopic topic;
  final Glyph glyph;
  final String detail;
  final VoidCallback onTap;

  /// Whether it is on, for one that is a switch, and what turns it.
  final bool? value;
  final ValueChanged<bool>? onChanged;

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
      value: value,
      onChanged: onChanged,
      onTap: onTap,
    ),
  );
}
