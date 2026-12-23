import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/setting_topic.dart';
import 'package:design/settings_colors.dart';
import 'package:design/spacing.dart';
import 'package:flutter/material.dart';

import '../model/notice_access.dart';
import '../model/words.dart';
import 'access_sheet.dart';
import 'captures_looks.dart';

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
    listenable: accessChanges(access),
    builder: (context, _) => !access.offered
        ? const SizedBox.shrink()
        : Padding(
            // Apart from the card above it, which another module adds.
            padding: const EdgeInsets.only(top: Space.s3),
            child: SettingCard(
              topic: topics.first,
              glyph: Glyph.inbox,
              color: SettingsColors.importExport,
              title: CaptureWords.access,
              detail: access.on
                  ? CaptureWords.accessOn
                  : CaptureWords.accessOff,
              onTap: () => showNoticeAccess(context, access),
            ),
          ),
  );
}
