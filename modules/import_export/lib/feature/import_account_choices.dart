import 'package:design/design_system.dart';
import 'package:design/spacing.dart';
import 'package:flutter/material.dart';
import 'package:ledger_accounts/model.dart' show Account;

import '../calc/import.dart' show AccountKey, AccountQuestion, addAccountAnswer;
import '../model/words.dart';

/// The import preview's question of each name of the file that is more
/// than one account of the book (COR-01), each account offered by its
/// name, currency and whether archived; and, once answered, what was
/// chosen, with 重選 to choose again. [onChoose] is told the name and the
/// account chosen ([addAccountAnswer] to add one), or null to choose
/// again; never while not [enabled], as while another file is read, the
/// questions shown being the last file's (review 118, R118-5).
class ImportAccountChoices extends StatelessWidget {
  const ImportAccountChoices({
    super.key,
    required this.asking,
    required this.chosen,
    required this.accounts,
    required this.onChoose,
    this.enabled = true,
  });

  final bool enabled;

  final List<AccountQuestion> asking;
  final Map<AccountKey, String> chosen;

  /// Every account of the book, in its order.
  final List<Account> accounts;
  final void Function(AccountKey key, String? id) onChoose;

  /// What [account] is offered as: its place among the book's accounts of
  /// its name added when another of them is kept in the same currency and
  /// is as archived.
  String _label(Account account) {
    final named = [
      for (final a in accounts)
        if (a.name == account.name) a,
    ];
    final alike = named.where(
      (a) => a.currency == account.currency && a.archived == account.archived,
    );
    return importAccountChoiceWords(
      account.name,
      account.currency,
      archived: account.archived,
      place: alike.length > 1 ? named.indexOf(account) + 1 : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(
      fontSize: TextSize.body,
      fontWeight: FontWeight.w700,
    );
    final asked = {for (final q in asking) q.key};
    void choose(AccountKey key, String? id) {
      if (enabled) onChoose(key, id);
    }

    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (:key, :among, :lines) in asking) ...[
          const SizedBox(height: Space.s2),
          Semantics(
            header: true,
            child: Text(
              importAccountQuestionWords(
                key.name,
                lines,
                among.length,
                place: key.place,
              ),
              style: style,
            ),
          ),
          Wrap(
            children: [
              for (final a in among)
                SmallLink(_label(a), () => choose(key, a.id)),
              SmallLink(
                importAccountAddWords(key.name),
                () => choose(key, addAccountAnswer),
              ),
            ],
          ),
        ],
        for (final MapEntry(:key, value: id) in chosen.entries)
          if (!asked.contains(key))
            if (id == addAccountAnswer
                    ? importAccountAddWords(key.name)
                    : accounts.where((a) => a.id == id).map(_label).firstOrNull
                case final label?) ...[
              const SizedBox(height: Space.s2),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    importAccountChosenWords(key.name, label, place: key.place),
                    style: style,
                  ),
                  SmallLink(importAccountAgainWords, () => choose(key, null)),
                ],
              ),
            ],
      ],
    );
    return IgnorePointer(ignoring: !enabled, child: column);
  }
}
