import 'package:design/dialogs.dart';
import 'package:design/words/words.dart';
import 'package:flutter/widgets.dart';

import '../ledger/services/name_uses.dart';
import '../messages/name_messages.dart';

/// Asks before the category, merchant or tag shown as [from] goes into
/// [into], saying how many it moves (A56, G27: one tap moved 43 with
/// nothing said first); not when it is on nothing.
Future<bool> askMerge(
  BuildContext context,
  NameUses uses, {
  required String from,
  required String into,
}) async =>
    _none(uses) ||
    await confirm(
      context,
      NameWords.mergeAsk(from, into),
      NameWords.merge,
      facts: _facts(uses),
    );

/// As [askMerge], before [name] is taken off its entries, which stay.
Future<bool> askNameDeleted(
  BuildContext context,
  NameUses uses,
  String name,
) async =>
    _none(uses) ||
    await confirm(
      context,
      NameWords.deleteAsk(name),
      Words.delete,
      danger: true,
      body: NameWords.deleteBody,
      facts: _facts(uses),
    );

bool _none(NameUses uses) => uses.entries == 0 && uses.recurring == 0;

List<DialogFact> _facts(NameUses uses) => [
  for (final (label, count) in [
    (NameWords.records, uses.entries),
    (NameWords.recurring, uses.recurring),
  ])
    if (count > 0) (label: label, value: NameWords.many(count), detail: null),
];
