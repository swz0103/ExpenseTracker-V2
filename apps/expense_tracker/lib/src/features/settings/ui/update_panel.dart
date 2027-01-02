import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/messages/update_messages.dart';

import 'package:design/components/one_line.dart';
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
/// to Android's installer, the bar running on for as long as that takes,
/// which takes the app's place; the panel is still there for one who said
/// no, or where Android did not install it, with why. It then has 安裝
/// and 晚一點再說 alone: whether to have this version was answered before
/// the download, and is not asked again. Nothing else is asked or said.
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
  /// Whether an install was tried here: a failure of before, of a look
  /// say, is not this panel's to tell.
  var _tried = false;

  /// Whether Android asks for its permission to install apps first.
  var _permission = false;

  /// What went wrong, in place of the notes' end; null while all is well.
  String? get _problem => _permission
      ? UpdateMessages.allowInstall
      : _tried
      ? widget.update.problem
      : null;

  Future<void> _install() async {
    setState(() {
      _tried = true;
      _permission = false;
    });
    final outcome = await widget.update.install();
    if (!mounted) return;
    setState(() => _permission = outcome == UpdateInstall.needsPermission);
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
                  child: Sentence(
                    problem,
                    style: const TextStyle(
                      fontSize: TextSize.body,
                      color: AppColors.negative,
                    ),
                  ),
                ),
              const SizedBox(height: Space.s4),
              if (widget.update.installing)
                ..._installing()
              else if (progress != null)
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
      const Sentence(UpdateMessages.noNotes, style: mutedBody),
  ];

  /// The download under way: a bar filling and 下載中 with how far, and
  /// 取消下載 while it can still be stopped.
  List<Widget> _download(double progress) => [
    _bar(
      LinearProgressIndicator(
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
    // installer: too late to stop then.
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

  /// With Android: a bar that runs on, as how far it is is not told, and
  /// what comes once it is done.
  List<Widget> _installing() => [
    _bar(
      LinearProgressIndicator(
        semanticsLabel: ProgressWords.installing,
        minHeight: 8,
        color: markOf(AppColors.accent),
        backgroundColor: AppColors.surface,
      ),
    ),
    const SizedBox(height: Space.s2),
    Text(
      UpdateMessages.installing(widget.update.afterInstall),
      textAlign: TextAlign.center,
      style: mutedBody,
    ),
  ];

  static Widget _bar(Widget bar) => ClipRRect(
    borderRadius: BorderRadius.circular(Radii.extraSmall),
    child: bar,
  );

  /// 更新, and 晚一點再說 and 略過這一版 side by side under it; 安裝 and
  /// 晚一點再說 once it is downloaded.
  List<Widget> _choices(UpdateInfo info) {
    final update = widget.update;
    return [
      DialogChoice(
        update.downloaded ? UpdateMessages.install : UpdateMessages.update,
        key: Keys.install,
        tone: ChoiceTone.main,
        onTap: update.busy ? null : _install,
      ),
      const SizedBox(height: Space.s2),
      Row(
        children: [
          _close(Keys.later, UpdateMessages.later, update.later),
          if (!update.downloaded)
            _close(Keys.skip, UpdateMessages.skip, () => update.skip(info)),
        ],
      ),
    ];
  }

  /// A choice that closes the panel, its [answer] kept.
  Widget _close(Key key, String label, VoidCallback answer) => Expanded(
    child: TextButton(
      key: key,
      style: wordButton(AppColors.muted),
      onPressed: () {
        answer();
        Navigator.of(context).pop();
      },
      child: Text(label),
    ),
  );
}
