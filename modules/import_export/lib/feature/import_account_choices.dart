import 'package:design/design_system.dart';
import 'package:design/spacing.dart';
import 'package:flutter/material.dart';
import 'package:ledger_accounts/model.dart' show Account;

import '../calc/import.dart'
    show AccountKey, AccountQuestion, LineExample, addAccountAnswer;
import '../model/words.dart';

/// The import preview's question of each name of the file that is more
/// than one account of the book (COR-01), told by the first of its lines,
/// each account offered by its name, currency, whether archived and its
/// latest entry, or, of one this import adds, its first line (review 121,
/// R121-2); and, once answered, what was chosen, with 重選 to choose
/// again. [onChoose] is told the name and the account chosen
/// ([addAccountAnswer] to add one), or null to choose again; never while
/// not [enabled], as while another file is read, the questions shown
/// being the last file's (review 118, R118-5).
class ImportAccountChoices extends StatelessWidget {
  const ImportAccountChoices({
    super.key,
    required this.asking,
    required this.chosen,
    required this.accounts,
    required this.onChoose,
    this.added = const [],
    this.examples = const {},
    this.joining = const {},
    this.enabled = true,
  });

  final bool enabled;

  final List<AccountQuestion> asking;
  final Map<AccountKey, String> chosen;

  /// Every account of the book, in its order.
  final List<Account> accounts;

  /// The accounts the import adds that an answer may be.
  final List<Account> added;

  /// The first lines of each question asked of this file, by its key:
  /// what a choice made is told by.
  final Map<AccountKey, List<LineExample>> examples;

  /// The questions asked of this file whose answer to add one joins the
  /// one the import adds of the name already (review 123, R123-6).
  final Set<AccountKey> joining;
  final void Function(AccountKey key, String? id) onChoose;

  /// What [account] is offered as: its place among the book's accounts of
  /// its name added when another of them is kept in the same currency and
  /// is as archived; and [about] it.
  String _label(Account account, {String? about}) {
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
      place: alike.length > 1 && named.contains(account)
          ? named.indexOf(account) + 1
          : null,
      about: about,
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

    String? chosenLabel(String id) {
      for (final a in [...accounts, ...added]) {
        if (a.id == id) return _label(a);
      }
      return null;
    }

    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final q in asking) ...[
          const SizedBox(height: Space.s2),
          Semantics(
            header: true,
            child: Text(
              importAccountQuestionWords(
                q.key.name,
                q.lines,
                q.among.length,
                several: q.several,
                examples: q.examples,
                renamed: q.renamed,
                archived: q.archived,
              ),
              style: style,
            ),
          ),
          Wrap(
            children: [
              for (final a in q.among)
                SmallLink(
                  _label(
                    a,
                    about: q.adding.contains(a.id)
                        ? importAccountAddingWords(q.latest[a.id])
                        : importAccountLatestWords(q.latest[a.id]),
                  ),
                  () => choose(q.key, a.id),
                ),
              SmallLink(
                importAccountAddWords(q.key.name, joins: q.joins),
                () => choose(q.key, addAccountAnswer),
              ),
            ],
          ),
        ],
        for (final MapEntry(:key, value: id) in chosen.entries)
          if (!asked.contains(key))
            if (id == addAccountAnswer
                    ? importAccountAddWords(
                        key.name,
                        joins: joining.contains(key),
                      )
                    : chosenLabel(id)
                case final label?) ...[
              const SizedBox(height: Space.s2),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    importAccountChosenWords(
                      key.name,
                      label,
                      examples: key.fileId == null
                          ? const []
                          : examples[key] ?? const [],
                    ),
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
