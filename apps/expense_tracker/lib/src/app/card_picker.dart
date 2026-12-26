import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:flutter/widgets.dart';
import 'package:ledger_captures/ledger_captures.dart'
    show CaptureCard, CaptureWords;

import '../core/ledger/ledger.dart';
import '../core/widgets/icons.dart';
import '../core/widgets/pickers.dart';
import '../features/accounts/forms/account_editor.dart' show editAccount;

/// Asks under [title] which of [ledger]'s cards a purchase was on: the
/// card's id, a new one made there and then, ending in [digits],
/// included;
/// [CaptureCard.none] for none of them, told as [skip]; null when
/// closed.
Future<String?> pickCardOf(
  BuildContext context,
  Ledger ledger,
  String title, {
  required String skip,
  required String digits,
}) async {
  List<Account> cards() => [
    for (final a in ledger.accounts.open)
      if (a.kind == AccountKind.card) a,
  ];
  final before = {for (final card in cards()) card.id};
  final picked = await pickOption<String>(
    context,
    title: title,
    selected: null,
    columns: 3,
    options: [
      for (final card in cards())
        Option(card.id, card.name, accountIcon(card), accountColor(card)),
      const Option(_new, CaptureWords.newCard, Glyph.add, AppColors.accent),
      Option(CaptureCard.none, skip, Glyph.close, AppColors.muted),
    ],
  );
  if (picked != _new || !context.mounted) return picked;
  await editAccount(context, ledger, kind: AccountKind.card, lastFour: digits);
  return cards().where((c) => !before.contains(c.id)).firstOrNull?.id;
}

/// What no account's id is.
const _new = '+';

/// Asks under [title] which of [among], [selected] marked: its id, or null
/// when closed.
Future<String?> pickAccountOf(
  BuildContext context,
  String title, {
  required String? selected,
  required List<Account> among,
}) => pickOption<String>(
  context,
  title: title,
  selected: selected,
  columns: 3,
  options: [
    for (final a in among)
      Option(a.id, a.name, accountIcon(a), accountColor(a)),
  ],
);
