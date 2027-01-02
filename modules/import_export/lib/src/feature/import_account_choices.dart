import 'package:design/design_system.dart';
import 'package:design/spacing.dart';
import 'package:flutter/material.dart';
import 'package:ledger_accounts/model.dart' show Account;

import '../calc/import.dart'
    show
        AccountKey,
        AccountQuestion,
        LineExample,
        addAccountAnswer,
        joinAddedAnswer;
import '../model/words.dart';

/// The import preview's question of each name of the file that is more
/// than one account of the book, told by the first of its lines,
/// each account offered by its name, currency, whether archived and its
/// latest entry, or, of one this import adds, its first line;
/// and, once answered, what was chosen, with 重選 to choose
/// again. [onChoose] is told the name and the account chosen
/// ([addAccountAnswer] to add one, [joinAddedAnswer] to put the lines in
/// the one the import adds), or null to choose again: what a choice made
/// is said as, whatever is chosen after; never while
/// not [enabled], as while another file is read, the questions shown
/// being the last file's.
class ImportAccountChoices extends StatelessWidget {
  const ImportAccountChoices({
    super.key,
    required this.asking,
    required this.chosen,
    required this.accounts,
    required this.onChoose,
    this.added = const [],
    this.examples = const {},
    this.enabled = true,
    this.hidden = false,
  });

  final bool enabled;

  /// Whether amounts are hidden: a line is then told by its day and what
  /// it was for.
  final bool hidden;

  final List<AccountQuestion> asking;
  final Map<AccountKey, String> chosen;

  /// Every account of the book, in its order.
  final List<Account> accounts;

  /// The accounts the import adds that an answer may be.
  final List<Account> added;

  /// The first lines of each question asked of this file, by its key:
  /// what a choice made is told by.
  final Map<AccountKey, List<LineExample>> examples;

  final void Function(AccountKey key, String? id) onChoose;

  LineExample _told(LineExample line) =>
      hidden ? (day: line.day, amount: '', what: line.what) : line;

  LineExample? _latest(AccountQuestion q, Account a) =>
      switch (q.latest[a.id]) {
        final line? => _told(line),
        null => null,
      };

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
                examples: [for (final line in q.examples) _told(line)],
                renamed: q.renamed,
                archived: q.archived,
                learned: q.learned,
                shared: q.shared,
                lost: q.lost,
                currency: q.key.currency,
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
                        ? importAccountAddingWords(_latest(q, a))
                        : importAccountLatestWords(_latest(q, a)),
                  ),
                  () => choose(q.key, a.id),
                ),
              if (q.joins)
                SmallLink(
                  importAccountAddWords(q.key.name, joins: true),
                  () => choose(q.key, joinAddedAnswer),
                ),
              SmallLink(
                importAccountAddWords(q.key.name),
                () => choose(q.key, addAccountAnswer),
              ),
            ],
          ),
        ],
        for (final MapEntry(:key, value: id) in chosen.entries)
          if (!asked.contains(key))
            if (id == addAccountAnswer || id == joinAddedAnswer
                    ? importAccountAddWords(
                        key.name,
                        joins: id == joinAddedAnswer,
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
                          : [
                              for (final line
                                  in examples[key] ?? const <LineExample>[])
                                _told(line),
                            ],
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
