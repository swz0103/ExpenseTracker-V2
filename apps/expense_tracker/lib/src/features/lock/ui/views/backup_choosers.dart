import 'dart:io';

import 'package:flutter/material.dart';

import 'package:design/design_system.dart';
import 'package:design/dialogs.dart';
import 'package:design/display/amount.dart' show fileSize;
import 'package:design/display/date.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';

import '../../../../core/messages/key_failures.dart';
import '../../../../core/messages/lock_messages.dart';
import '../../../../core/platform/drive_backups.dart';
import '../../../../core/platform/startup_state.dart';

/// The ledgers [kept] on this phone before an earlier restore, each by
/// when its backup was taken and how much it holds; null when none is
/// chosen.
Future<File?> chooseKeptLedger(
  BuildContext context,
  List<(File, BackupFacts?)> kept,
) async {
  final chosen = await _chooseBackup(context, [
    for (final (file, header) in kept)
      keptLabel(
        header,
        broughtBack: file.uri.pathSegments.last.startsWith('brought-back'),
      ),
  ]);
  return chosen == null ? null : kept[chosen].$1;
}

/// The backups on Google Drive, [kept], each by when it was made and how
/// big it is; null when none is chosen. Its name says the same day again,
/// and long, so it is left out (2026-12-25).
Future<DriveFile?> chooseDriveBackup(
  BuildContext context,
  List<DriveFile> kept,
) async {
  final files = [...kept]..sort((a, b) => b.taken.compareTo(a.taken));
  final chosen = await _chooseBackup(context, [
    for (final file in files)
      (
        label: formatYMdHm(file.taken),
        detail: file.size > 0 ? fileSize(file.size) : '',
      ),
  ]);
  return chosen == null ? null : files[chosen];
}

/// Asks which backup of [backups], newest first, on one box: when it was
/// made, what is known of it at the right, and a line between one and the
/// next. Its place in the list; null when none is chosen.
Future<int?> _chooseBackup(
  BuildContext context,
  List<({String label, String detail})> backups,
) => showPanel<int>(
  context,
  (context) => DialogBlock(
    title: LockWords.pickBackup,
    content: GroupBox(
      color: PressColors.choice,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, (:label, :detail)) in backups.indexed) ...[
            if (i > 0) const Divider(height: 1, indent: Space.s4),
            MergeSemantics(
              child: InkWell(
                key: Keys.choice(i),
                onTap: () => Navigator.of(context).pop(i),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: Space.target),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Space.s4,
                      vertical: Space.s2,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            label,
                            style: const TextStyle(
                              fontSize: TextSize.body,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: Space.s2),
                        Text(detail, style: mutedSmall),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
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
