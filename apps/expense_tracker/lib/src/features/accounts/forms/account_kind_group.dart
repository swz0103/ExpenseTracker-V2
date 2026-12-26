import 'package:flutter/material.dart';

import 'package:design/dialogs.dart';
import 'package:design/design_system.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';

import '../../../core/ledger/ledger.dart';
import '../../../core/widgets/icons.dart' show groupName;
import '../../../core/messages/validation_messages.dart'
    show kindChangeInUseWords, kindChangeQuestion;
import '../ui/accounts.dart' show walletKinds;
import 'account_editor_state.dart';

// 類型 on the account form: the kinds offered, and a kind changed only as
// D125 lets it.

extension KindGroup on AccountEditorState {
  /// The kinds the form offers: those of 帳戶, and the account's own
  /// when it is of another.
  List<AccountKind> get _kinds {
    final old = oldAccount;
    return [
      for (final kind in walletKinds)
        // No card for an account kept in another currency (D125).
        if (accountForm.kindOffered(kind)) kind,
      if (old != null && !walletKinds.contains(old.kind)) old.kind,
    ];
  }

  /// What a kind's pill reads.
  String _kindLabelOf(AccountKind kind) => switch (kind) {
    AccountKind.bank => Words.bankKind,
    AccountKind.wallet => Words.walletKind,
    _ => groupName(kind),
  };

  /// 類型: the kinds of 帳戶 as pills. An account with records keeps
  /// its kind, said under them (D125).
  Widget kindGroup() {
    final locked = accountForm.kindLocked;
    return FormGroup(
      title: Words.accountKind,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (largeText(context))
            Wrap(
              spacing: Space.s2,
              children: [for (final kind in _kinds) _kindPill(kind, locked)],
            )
          else
            Row(
              children: [
                for (final (i, kind) in _kinds.indexed) ...[
                  if (i > 0) const SizedBox(width: Space.s2),
                  Expanded(child: _kindPill(kind, locked)),
                ],
              ],
            ),
          if (locked)
            Padding(
              padding: const EdgeInsets.only(top: Space.s2),
              child: Text(kindChangeInUseWords, style: mutedSmall),
            ),
        ],
      ),
    );
  }

  Widget _kindPill(AccountKind kind, bool locked) => ChoicePill(
    label: _kindLabelOf(kind),
    selected: kind == accountForm.kind,
    onTap: locked ? null : () => _pickKind(kind),
  );

  /// [kind] picked. An account already kept starts over as it, asked
  /// first (D125); its balance and limit fields show the fresh start.
  Future<void> _pickKind(AccountKind kind) async {
    if (accountForm.asksBeforeKind(kind)) {
      final (title, action, body) = kindChangeQuestion(_kindLabelOf(kind));
      final ok = await confirm(context, title, action, body: body);
      if (!ok || !mounted) return;
    }
    setFields(() {
      accountForm.changeKind(kind);
      if (balanceField.text != accountForm.balance) {
        balanceField.text = accountForm.balance;
      }
      if (limitField.text != accountForm.limit) {
        limitField.text = accountForm.limit;
      }
    });
  }
}
