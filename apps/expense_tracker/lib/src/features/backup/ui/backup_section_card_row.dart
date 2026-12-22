import 'package:flutter/material.dart';

import 'package:design/findable.dart';

import 'package:design/setting_topic.dart';

import 'package:design/glyphs.dart';
import 'package:design/design_system.dart';
import 'package:design/theme.dart';

import '../../../core/messages/backup_messages.dart';

import 'package:design/spacing.dart';
import 'package:design/shape.dart';

/// A setting on a [BackupCard]: its name, and on the right its value
/// with › or a control.
class BackupCardRow extends StatelessWidget {
  const BackupCardRow({
    super.key,
    required this.title,
    this.detail,
    this.value,
    this.trailing,
    this.onTap,
  });

  final String title;
  final String? detail;
  final String? value;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(Radii.medium),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: Space.target),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  OneLine(
                    title,
                    style: const TextStyle(
                      fontSize: TextSize.body,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (detail != null) Text(detail!, style: mutedCaption),
                ],
              ),
            ),
            if (value != null)
              Padding(
                padding: const EdgeInsets.only(right: Space.s2),
                child: OneLine(
                  '${value!} ›',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppColors.muted,
                  ),
                ),
              ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

/// The folder card's notice that the folder chosen no longer lets the app
/// write, with 重新選擇, which opens the chooser again.
class FolderDeniedRow extends StatelessWidget {
  const FolderDeniedRow({
    super.key,
    required this.color,
    required this.onChoose,
  });

  final Color color;
  final VoidCallback? onChoose;

  @override
  Widget build(BuildContext context) {
    final ink = deepOf(color);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: Space.target),
      child: Row(
        children: [
          Expanded(
            child: Text(
              BackupWords.folderDenied,
              style: const TextStyle(
                fontSize: TextSize.body,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          TextButton(
            key: Keys.chooseFolderAgain,
            style: wordButton(ink),
            onPressed: onChoose,
            child: const Text(BackupWords.chooseFolderAgain),
          ),
        ],
      ),
    );
  }
}

/// A way of backing up as a card of the settings: its icon, name and tick, then
/// its settings below thin rules, each with its value on the right.
class BackupCard extends StatelessWidget {
  const BackupCard({
    super.key,
    required this.topic,
    required this.glyph,
    required this.color,
    required this.title,
    required this.value,
    required this.onChanged,
    required this.rows,
  });

  final SettingTopic topic;
  final Glyph glyph;
  final Color color;
  final String title;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    final change = onChanged;
    return Findable(
      topic: topic,
      child: ColorCard(
        controlsInside: true,
        color: color,
        ground: AppColors.surface,
        radius: Radii.largeIncreased,
        padding: const EdgeInsets.all(Space.s3).copyWith(right: Space.s2),
        child: Column(
          children: [
            ToggleRow(
              value: value,
              onChanged: change,
              label: title,
              child: Row(
                children: [
                  TintedIcon(glyph, value ? color : AppColors.faint),
                  const SizedBox(width: Space.s3),
                  Expanded(child: OneLine(title, style: AcrossCard.titleStyle)),
                  TickSwitch(
                    value: value,
                    color: color,
                    label: title,
                    onChanged: change,
                  ),
                ],
              ),
            ),
            for (final row in rows) ...[
              const Padding(
                padding: EdgeInsets.only(right: Space.s2),
                child: Divider(height: 12),
              ),
              row,
            ],
          ],
        ),
      ),
    );
  }
}
