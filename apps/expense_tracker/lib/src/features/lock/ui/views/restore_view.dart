import 'package:flutter/material.dart';

import 'package:design/glyphs.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/code_field.dart';
import 'package:design/design_system.dart';

import 'lock_parts.dart';

import 'package:design/words/words.dart';

import '../../../../core/messages/backup_messages.dart';
import '../../../../core/messages/key_messages.dart';
import '../../../../core/messages/lock_messages.dart' show LockWords;

/// Where a backup to restore is found.
enum RestoreSource {
  file(Glyph.folder, LockWords.fromFile),
  drive(Glyph.cloud, BackupWords.driveShort),
  kept(Glyph.reset, LockWords.fromKept);

  const RestoreSource(this.glyph, this.label);

  final Glyph glyph;
  final String label;
}

/// Restoring a ledger from a backup: where it is found, side by side; once
/// one is chosen, when it was taken, and what opens it, as the backup says
/// ([hint]): its recovery code or backup passphrase, or for an older
/// backup its ledger's password too.
class RestoreView extends StatelessWidget {
  const RestoreView({
    super.key,
    required this.file,
    required this.secret,
    required this.recovery,
    required this.busy,
    required this.onSubmit,
    this.onToggleRecovery,
    this.onPickFile,
    this.onPickDrive,
    this.onBack,
    this.problem,
    this.waiting,
    this.source,
    this.about,
    this.readable = false,
    this.onPickKept,
    this.hint = KeyWords.restoreHint,
    this.passphrase = false,
  });

  /// The backup's path: typed, or filled in by [onPickFile].
  final TextEditingController file;
  final TextEditingController secret;

  /// Whether [secret] is the recovery code rather than the password.
  final bool recovery;
  final bool busy;
  final VoidCallback onSubmit;

  /// Between the password and the recovery code; none when the backup
  /// chosen has no password to open it with.
  final VoidCallback? onToggleRecovery;

  /// What the form asks for, said under its title.
  final String hint;

  /// Whether the backup's own password opens it as well as the code.
  final bool passphrase;

  /// Opens the system's file chooser; none where the path is typed.
  final VoidCallback? onPickFile;

  /// Chooses one of the backups on Google Drive; none off Android.
  final VoidCallback? onPickDrive;

  /// Back to the first screen; none when there is nothing to go back to.
  final VoidCallback? onBack;
  final String? problem;

  /// Said in place of [problem] while what opens the backup may not be
  /// typed: the wait after too many wrong tries, counting down.
  final String? waiting;

  /// Where the backup chosen was found; null before one is.
  final RestoreSource? source;

  /// When the chosen backup was taken and what it holds, or that it is
  /// none ([readable] false).
  final String? about;
  final bool readable;

  /// Chooses the ledger kept before an earlier restore; none when there
  /// is none.
  final VoidCallback? onPickKept;

  @override
  Widget build(BuildContext context) {
    final typed = onPickFile == null;
    // Where it is chosen, what opens it is asked once there is one.
    final asks = typed || file.text.isNotEmpty;
    final waiting = asks ? this.waiting : null;
    final sources = [
      if (onPickFile case final pick?) (RestoreSource.file, pick),
      if (onPickDrive case final pick?) (RestoreSource.drive, pick),
      if (onPickKept case final pick?) (RestoreSource.kept, pick),
    ];
    return LockForm(
      title: '從備份還原',
      hint: asks ? hint : null,
      fields: [
        if (sources.isNotEmpty)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, (from, pick)) in sources.indexed) ...[
                  if (i > 0) const SizedBox(width: Space.s2),
                  Expanded(
                    child: _Source(
                      from,
                      chosen: from == source,
                      onTap: busy ? null : pick,
                    ),
                  ),
                ],
              ],
            ),
          ),
        if (typed)
          PasswordField(controller: file, hint: '備份檔路徑', hidden: false),
        if (about case final about?) _About(about, readable: readable),
        if (asks)
          if (recovery)
            CodeField(
              controller: secret,
              label: passphrase
                  ? KeyWords.recoveryOrPassphrase
                  : KeyWords.recoveryCode,
              password: passphrase,
              enabled: waiting == null,
              onSubmitted: onSubmit,
            )
          else
            PasswordField(
              controller: secret,
              hint: KeyWords.password,
              enabled: waiting == null,
              onSubmitted: onSubmit,
            ),
      ],
      action: asks ? Words.restore : null,
      actionKey: Keys.restoreGo,
      busy: busy,
      onSubmit: onSubmit,
      problem: problem,
      waiting: waiting,
      extras: [
        if (onToggleRecovery case final toggle? when asks)
          LockLink(
            recovery ? LockWords.usePassword : '忘記密碼？用救援碼',
            toggle,
            busy: busy,
          ),
        if (onBack case final back?)
          LockLink(Words.back, back, busy: busy, key: Keys.back),
      ],
    );
  }
}

/// One place a backup is found: its icon over its name, on one solid
/// colour once the backup chosen is from it.
class _Source extends StatelessWidget {
  const _Source(this.source, {required this.chosen, required this.onTap});

  final RestoreSource source;
  final bool chosen;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ink = chosen ? solidInk(AppColors.accent) : AppColors.accent;
    return Semantics(
      button: true,
      selected: chosen,
      enabled: onTap != null,
      child: Material(
        color: chosen ? solidFill(AppColors.accent) : PressColors.choice,
        borderRadius: BorderRadius.circular(Radii.large),
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.large),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Space.s1,
              vertical: Space.s4,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                GlyphIcon(source.glyph, size: 26, color: ink, tinted: false),
                const SizedBox(height: Space.s2),
                Text(
                  source.label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: TextSize.small,
                    fontWeight: FontWeight.w700,
                    color: ink,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// What the backup chosen says of itself, or that it is none.
class _About extends StatelessWidget {
  const _About(this.about, {required this.readable});

  final String about;
  final bool readable;

  @override
  Widget build(BuildContext context) {
    final color = readable ? AppColors.accent : AppColors.danger;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.s2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          GlyphIcon(
            readable ? Glyph.check : Glyph.info,
            size: 18,
            color: color,
          ),
          const SizedBox(width: Space.s2),
          Flexible(
            child: Text(
              about,
              style: TextStyle(
                fontSize: TextSize.small,
                fontWeight: FontWeight.w700,
                color: readable ? AppColors.ink : color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
