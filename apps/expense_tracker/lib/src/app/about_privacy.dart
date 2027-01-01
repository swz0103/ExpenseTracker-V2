import 'package:flutter/material.dart';

import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/settings_colors.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';

import '../core/messages/legal_messages.dart';
import 'about_legal.dart';

/// 關於 › 資料與隱私: what it comes to on the card at the top; then what
/// goes over the internet, what is read in and what is deleted how, each
/// a line saying the one thing that matters, with the rest under it at a
/// tap (2026-12-25; it had been a panel of grey sentences). Nothing of
/// [PrivacyWords] is left out.
class PrivacyPage extends StatelessWidget {
  const PrivacyPage({super.key});

  static Glyph _glyphOf(PrivacyItem item) => switch (item) {
    PrivacyItem.book => Glyph.lock,
    PrivacyItem.tracking => Glyph.eyeOff,
    PrivacyItem.diagnostics => Glyph.tool,
    PrivacyItem.prices => Glyph.investment,
    PrivacyItem.lottery => Glyph.ticket,
    PrivacyItem.updates => Glyph.reset,
    PrivacyItem.drive => Glyph.cloud,
    PrivacyItem.system => Glyph.phone,
    PrivacyItem.calendar => Glyph.calendar,
    PrivacyItem.scan => Glyph.scan,
    PrivacyItem.notices => Glyph.card,
    PrivacyItem.mail => Glyph.mail,
    PrivacyItem.statements => Glyph.clockDollar,
    PrivacyItem.deletePhone => Glyph.phone,
    PrivacyItem.deleteFolder => Glyph.folder,
    PrivacyItem.deleteDrive => Glyph.cloud,
    PrivacyItem.deleteSystem => Glyph.gear,
    PrivacyItem.deleteCalendar => Glyph.calendar,
  };

  @override
  Widget build(BuildContext context) => LegalPage(
    title: PrivacyWords.title,
    children: [
      const LegalHero(
        mark: SquareIcon(Glyph.lock, SettingsColors.main, size: IconTile.hero),
        title: PrivacyWords.gist,
        detail: PrivacyWords.gistDetail,
      ),
      for (final (heading, items) in PrivacyWords.sections) ...[
        RuleHead(heading),
        GroupBox(
          color: AppColors.surface,
          padding: const EdgeInsets.symmetric(vertical: Space.s1),
          child: Column(
            children: [
              for (final item in items)
                FoldRow(
                  key: ValueKey(item),
                  glyph: _glyphOf(item),
                  title: item.title,
                  detail: item.gist,
                  child: (_) => Padding(
                    padding: const EdgeInsets.fromLTRB(
                      Space.s3 + IconTile.small + Space.s3,
                      0,
                      Space.s4,
                      Space.s3,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (i, line) in item.told.indexed) ...[
                          if (i > 0) const SizedBox(height: Space.s2),
                          Text(
                            line,
                            style: const TextStyle(
                              fontSize: TextSize.small,
                              height: 1.5,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
      const SizedBox(height: Space.s4),
      const CopyLink(
        PrivacyWords.copyLink,
        link: PrivacyWords.policyUrl,
        copied: PrivacyWords.linkCopied,
      ),
    ],
  );
}
