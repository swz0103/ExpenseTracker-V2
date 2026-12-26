import 'package:flutter/material.dart';

import 'package:design/controls.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';

import '../../../core/messages/compose_messages.dart';
import '../../../core/widgets/amount_pad.dart';
import '../../../core/widgets/pickers.dart';
import '../model/compose_form.dart';
import 'composer_pickers.dart';
import 'composer_state.dart';

// A transfer's two ends picked under the form, in the keypad's place.

extension ComposerEnds on ComposerState {
  /// A transfer's end card tapped: with the keypad under the form, the
  /// accounts open in its place (tapped again, the keypad comes back);
  /// otherwise in the form's place.
  Future<void> pickEnd({required bool from}) async {
    if (padShown) {
      update(() => typing.fromEnd = typing.fromEnd == from ? null : from);
      return;
    }
    final picked = await chooseAccount(
      from ? EndWords.from : EndWords.to,
      from ? form.account : form.to,
    );
    if (picked != null) update(() => _take(picked, from: from));
  }

  void _take(String id, {required bool from}) =>
      from ? form.setFrom(id) : form.setTo(id);

  /// The accounts two to a row with their balances, as tall as the keys
  /// they stand in for; the other end's account faded, not to be picked.
  Widget endsPanel({required bool from}) => ColoredBox(
    color: AppColors.group,
    child: Padding(
      padding: AmountPad.padding,
      child: SizedBox(
        height: AmountPad.keysHeight(context),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    from ? EndWords.from : EndWords.to,
                    style: mutedSmall,
                  ),
                ),
                SmallLink(
                  Words.done,
                  () => update(() => typing.fromEnd = null),
                ),
              ],
            ),
            Expanded(
              child: SingleChildScrollView(
                child: AccountChoices(
                  ledger: composerLedger,
                  selected: from ? form.account : form.to,
                  off: from ? form.to : form.account,
                  ring: color,
                  onPick: (id) => update(() {
                    _take(id, from: from);
                    typing.fromEnd = null;
                  }),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
