import 'dart:async';

import 'package:design/components/buttons.dart';
import 'package:design/components/setting_card.dart';
import 'package:design/feedback.dart';
import 'package:design/glyphs.dart';
import 'package:design/keys.dart';
import 'package:design/settings_colors.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../../../core/messages/update_messages.dart';
import '../model/update_opening.dart';

/// 更新後自動打開 in 關於: on only while the phone allows it as well, read
/// again on each return to the app. Turning it on leads to the system's
/// page where the phone has yet to allow it; turned off with the phone
/// still allowing it, a button under the card leads there to take it back.
class UpdateOpeningCard extends StatefulWidget {
  const UpdateOpeningCard(this.opening, {super.key});

  final UpdateOpening opening;

  @override
  State<UpdateOpeningCard> createState() => _UpdateOpeningCardState();
}

class _UpdateOpeningCardState extends State<UpdateOpeningCard>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_read());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_read());
  }

  Future<void> _read() async {
    final refused = await widget.opening.read();
    if (refused && mounted) showNote(context, AboutWords.openingRefused);
  }

  Future<void> _turn(bool on) async {
    if (on && widget.opening.asksFirst) {
      showNote(context, AboutWords.allowOpening);
    }
    if (!await widget.opening.turn(on)) _noPage();
  }

  Future<void> _takeBack() async {
    if (!await widget.opening.openPage()) _noPage();
  }

  void _noPage() {
    if (mounted) showNote(context, AboutWords.openingNoPage);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.opening,
    builder: (context, _) {
      final on = widget.opening.on;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SettingCard(
            topic: AboutTopics.opening,
            glyph: Glyph.reset,
            color: SettingsColors.main,
            title: AboutWords.opening,
            detail: AboutWords.openingDetail,
            value: on,
            onChanged: _turn,
            onTap: () => _turn(!on),
          ),
          if (widget.opening.allowedForNothing)
            TextButton(
              key: Keys.openingTakeBack,
              style: wordButton(AppColors.muted),
              onPressed: _takeBack,
              child: const Text(AboutWords.openingTakeBack),
            ),
        ],
      );
    },
  );
}
