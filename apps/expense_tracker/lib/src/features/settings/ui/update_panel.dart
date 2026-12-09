import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/messages/update_messages.dart';

import 'package:design/display/amount.dart';
import 'package:design/theme.dart';

import '../model/app_update.dart';

import 'package:design/components/buttons.dart';
import 'package:design/keys.dart';
import 'package:design/shape.dart';
import 'package:design/components/panels.dart';
import 'package:design/dialogs.dart';
import 'package:design/spacing.dart';
import 'package:design/words/progress_words.dart';

/// A newer version: its name and what it changes in a few lines, with
/// 更新, and 晚一點再說 or 略過這一版 under it. Only these close it: not a
/// tap beside it nor back, so it is not lost by a slip on opening the
/// app. 更新 downloads it in the same panel, a bar filling, and hands it
/// to Android's installer; nothing else is asked or said unless
/// something goes wrong.
Future<void> showUpdatePanel(BuildContext context, AppUpdate update) async {
  final info = update.newer;
  if (info == null) return;
  await showPanel<void>(
    context,
    (context) => PopScope(
      canPop: false,
      child: _UpdatePanel(update: update, info: info),
    ),
    dismissible: false,
  );
}

class _UpdatePanel extends StatefulWidget {
  const _UpdatePanel({required this.update, required this.info});

  final AppUpdate update;
  final UpdateInfo info;

  @override
  State<_UpdatePanel> createState() => _UpdatePanelState();
}

class _UpdatePanelState extends State<_UpdatePanel> {
  /// What went wrong, in place of the notes' end; null while all is well.
  String? _problem;

  Future<void> _install() async {
    setState(() => _problem = null);
    final outcome = await widget.update.install();
    if (!mounted) return;
    switch (outcome) {
      case UpdateInstall.started:
        Navigator.of(context).pop();
      case UpdateInstall.needsPermission:
        setState(() => _problem = UpdateMessages.allowInstall);
      case UpdateInstall.damaged:
      case UpdateInstall.rejected:
        setState(
          () =>
              _problem = widget.update.problem ?? UpdateMessages.downloadFailed,
        );
      case null:
        // Cancelled, or nothing to install: only a failure is said.
        setState(() => _problem = widget.update.problem);
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = widget.info;
    return DialogFrame(
      child: ListenableBuilder(
        listenable: widget.update,
        builder: (context, _) {
          final progress = widget.update.progress;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                UpdateMessages.newVersion(info.name),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: TextSize.heading,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: Space.s4),
              ..._notes(info),
              if (_problem case final problem?)
                Padding(
                  padding: const EdgeInsets.only(top: Space.s2),
                  child: Text(
                    problem,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: TextSize.body,
                      color: AppColors.negative,
                    ),
                  ),
                ),
              const SizedBox(height: Space.s4),
              if (progress != null)
                ..._download(progress)
              else
                ..._choices(info),
            ],
          );
        },
      ),
    );
  }

  /// What the version changes, a line each after a dot, or 修正與改進
  /// when it says nothing.
  List<Widget> _notes(UpdateInfo info) => [
    for (final line in info.notes)
      Padding(
        padding: const EdgeInsets.only(bottom: Space.s2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              UpdateMessages.noteMark,
              style: TextStyle(
                fontSize: TextSize.body,
                color: AppColors.accent,
              ),
            ),
            Expanded(
              child: Text(
                line,
                style: const TextStyle(fontSize: TextSize.body),
              ),
            ),
          ],
        ),
      ),
    if (info.notes.isEmpty)
      const Text(
        UpdateMessages.noNotes,
        textAlign: TextAlign.center,
        style: mutedBody,
      ),
  ];

  /// The download under way: a bar filling and 下載中 with how far, and
  /// 取消下載 while it can still be stopped.
  List<Widget> _download(double progress) => [
    ClipRRect(
      borderRadius: BorderRadius.circular(Radii.extraSmall),
      child: LinearProgressIndicator(
        value: progress,
        semanticsLabel: ProgressWords.downloading,
        semanticsValue: ratioWholePercent(progress),
        minHeight: 8,
        color: markOf(AppColors.accent),
        backgroundColor: AppColors.surface,
      ),
    ),
    const SizedBox(height: Space.s2),
    Text(
      UpdateMessages.downloading(progress),
      textAlign: TextAlign.center,
      style: mutedBody,
    ),
    // Gone once asked, and once the file is complete and handed to the
    // installer: too late to stop then (review 31).
    if (widget.update.canCancel) ...[
      const SizedBox(height: Space.s2),
      TextButton(
        key: Keys.cancelDownload,
        style: wordButton(AppColors.muted),
        onPressed: () => unawaited(widget.update.cancelDownload()),
        child: const Text(UpdateMessages.cancelDownload),
      ),
    ],
  ];

  /// 更新, and 晚一點再說 and 略過這一版 side by side under it.
  List<Widget> _choices(UpdateInfo info) => [
    DialogChoice(
      UpdateMessages.install,
      key: Keys.install,
      tone: ChoiceTone.main,
      onTap: widget.update.busy ? null : _install,
    ),
    const SizedBox(height: Space.s2),
    Row(
      children: [
        Expanded(
          child: TextButton(
            key: Keys.later,
            style: wordButton(AppColors.muted),
            onPressed: () {
              widget.update.later();
              Navigator.of(context).pop();
            },
            child: const Text(UpdateMessages.later),
          ),
        ),
        Expanded(
          child: TextButton(
            key: Keys.skip,
            style: wordButton(AppColors.muted),
            onPressed: () {
              widget.update.skip(info);
              Navigator.of(context).pop();
            },
            child: const Text(UpdateMessages.skip),
          ),
        ),
      ],
    ),
  ];
}
