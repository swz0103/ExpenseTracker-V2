import 'package:flutter/material.dart';

import 'package:design/findable.dart';

import 'package:design/setting_topic.dart';

import 'package:design/glyphs.dart';
import 'package:design/design_system.dart';
import 'package:design/spacing.dart';
import 'package:design/shape.dart';
import 'package:design/display/amount.dart' show megabytes;
import 'package:design/theme.dart' show mutedSmall;

import '../../../core/messages/backup_messages.dart';
import '../model/backup_manager.dart';

/// 匯出一份 or 還原: a tinted button with an icon.
class ManualBackup extends StatelessWidget {
  const ManualBackup({
    super.key,
    required this.topic,
    required this.glyph,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final SettingTopic topic;
  final Glyph glyph;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = deepOf(color);
    return Findable(
      topic: topic,
      child: ColorCard(
        color: color,
        radius: Radii.large,
        amount: 0.18,
        label: label,
        onTap: onTap,
        padding: const EdgeInsets.symmetric(
          vertical: Space.s4,
          horizontal: Space.s2,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            GlyphIcon(glyph, size: 20, color: ink, tinted: false),
            const SizedBox(width: Space.s2),
            Flexible(
              child: OneLine(
                label,
                style: TextStyle(
                  fontSize: TextSize.title,
                  fontWeight: FontWeight.w800,
                  color: ink,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// How many backups the app keeps on the phone, and how big (review 134
/// #5): counted away from the build, and not shown while counting, when
/// there are none, or they cannot be counted (review 137 #5). Counted
/// again only when it may have changed (review 139, LOW-5): once the
/// manager tells its own backups changed (the weekly one written as a
/// book is opened or unlocked, review 142 LOW-7: on coming back to the
/// app it may still be writing); a backup handed over by hand; another
/// ledger's backups. Never each time the section is drawn anew.
class OwnBackupsNote extends StatefulWidget {
  const OwnBackupsNote(this.backupManager, {super.key});

  final BackupManager backupManager;

  @override
  State<OwnBackupsNote> createState() => _OwnBackupsNoteState();
}

class _OwnBackupsNoteState extends State<OwnBackupsNote> {
  late Future<({int count, int bytes})?> _own;
  DateTime? _exportedAt;

  @override
  void initState() {
    super.initState();
    _count();
    widget.backupManager.ownBackupsChanged.addListener(_changed);
  }

  @override
  void dispose() {
    widget.backupManager.ownBackupsChanged.removeListener(_changed);
    super.dispose();
  }

  void _count() {
    _exportedAt = widget.backupManager.exportedAt;
    _own = widget.backupManager.ownBackups();
  }

  void _changed() => setState(_count);

  @override
  void didUpdateWidget(OwnBackupsNote old) {
    super.didUpdateWidget(old);
    if (old.backupManager != widget.backupManager) {
      old.backupManager.ownBackupsChanged.removeListener(_changed);
      widget.backupManager.ownBackupsChanged.addListener(_changed);
      _count();
    } else if (widget.backupManager.exportedAt != _exportedAt) {
      _count();
    }
  }

  @override
  Widget build(BuildContext context) =>
      FutureBuilder<({int count, int bytes})?>(
        future: _own,
        builder: (context, found) => switch (found.data) {
          (:final count, :final bytes) when count > 0 => Padding(
            padding: const EdgeInsets.only(top: Space.s2),
            child: Text(
              BackupWords.ownBackups(count, megabytes(bytes)),
              style: mutedSmall,
            ),
          ),
          _ => const SizedBox.shrink(),
        },
      );
}
