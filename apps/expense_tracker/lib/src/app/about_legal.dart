import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:design/app_mark.dart';
import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/settings_colors.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';

import '../core/messages/legal_messages.dart';

/// 關於 › 開源授權: Flutter's license page, headed by the app's own
/// notice (GPL-3.0 with its additional permission, no warranty, where the
/// source is) and listing every component the build carries: the Dart
/// packages Flutter finds itself, and those it does not
/// (BundledLicenses, registered as the app starts).
void showLicenses(BuildContext context, {required String version}) =>
    showLicensePage(
      context: context,
      applicationName: Words.appName,
      applicationVersion: version,
      applicationIcon: const Padding(
        padding: EdgeInsets.all(Space.s3),
        child: ClipRRect(
          borderRadius: BorderRadius.all(Radius.circular(Space.s3)),
          child: AppMark(size: 56),
        ),
      ),
      applicationLegalese: LicenseWords.legalese,
    );

/// 關於 › 資料與隱私: docs/privacy.md, shortened ([PrivacyWords]), with
/// the full policy's address to copy.
Future<void> showPrivacy(BuildContext context) => showPanel<void>(
  context,
  (context) => CenterPanel(
    glyph: Glyph.lock,
    color: SettingsColors.about,
    title: PrivacyWords.title,
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (heading, lines) in PrivacyWords.sections) ...[
          Padding(
            padding: const EdgeInsets.only(top: Space.s3, bottom: Space.s1),
            child: Text(
              heading,
              style: const TextStyle(
                fontSize: TextSize.title,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          for (final line in lines)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.s1),
              child: Text(line, style: mutedSmall),
            ),
        ],
        const SizedBox(height: Space.s3),
        Text(PrivacyWords.fullPolicy, style: mutedSmall),
        SelectableText(PrivacyWords.policyUrl, style: mutedSmall),
      ],
    ),
    actions: [
      PanelButton(
        PrivacyWords.copyLink,
        onTap: () async {
          await Clipboard.setData(
            const ClipboardData(text: PrivacyWords.policyUrl),
          );
          if (context.mounted) showNote(context, PrivacyWords.linkCopied);
        },
      ),
      PanelButton(Words.done, onTap: () => Navigator.of(context).pop()),
    ],
  ),
);
