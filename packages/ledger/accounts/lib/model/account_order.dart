import 'package:ledger_entries/model.dart' show AccountKind;

import 'account.dart';

/// The kinds 帳戶 holds, in the order 依類型重新排 puts them. Money
/// paid for someone and loans have a page of their own.
const walletKinds = [
  AccountKind.cash,
  AccountKind.wallet,
  AccountKind.bank,
  AccountKind.card,
];

/// Of [open], the accounts of a book in use in the order it keeps them,
/// those of [walletKinds] as 帳戶 lists them: those placed there in their
/// places ([Account.place]), then the others by kind ([accountsByKind]).
List<Account> walletOrder(Iterable<Account> open) {
  final wallet = accountsByKind(open);
  final order = {for (final (i, a) in wallet.indexed) a.id: i};
  return wallet..sort((a, b) {
    final pa = a.place, pb = b.place;
    if (pa != null && pb != null && pa != pb) return pa.compareTo(pb);
    if (pa != null && pb == null) return -1;
    if (pa == null && pb != null) return 1;
    return order[a.id]!.compareTo(order[b.id]!);
  });
}

/// Of [open], those of [walletKinds] a kind after another, each kind's in
/// the order the book keeps them: 依類型重新排, whatever their places.
List<Account> accountsByKind(Iterable<Account> open) => [
  for (final kind in walletKinds)
    for (final a in open)
      if (a.kind == kind) a,
];

/// [accounts] by the most [worth], those of one worth as they were.
List<Account> accountsByWorth(
  List<Account> accounts,
  int Function(Account) worth,
) => _by(accounts, (a, b) => worth(b).compareTo(worth(a)));

/// [accounts] by the day each was last used, the latest first and those
/// never used last, as they were.
List<Account> accountsByLastUse(
  List<Account> accounts,
  Map<String, DateTime> lastUsedOn,
) {
  final never = DateTime.utc(1);
  DateTime last(Account a) => lastUsedOn[a.id] ?? never;
  return _by(accounts, (a, b) => last(b).compareTo(last(a)));
}

/// [accounts] sorted by [compare], those it holds alike as they were.
List<Account> _by(
  List<Account> accounts,
  int Function(Account a, Account b) compare,
) {
  final placed = [...accounts.indexed]
    ..sort((a, b) {
      final by = compare(a.$2, b.$2);
      return by != 0 ? by : a.$1.compareTo(b.$1);
    });
  return [for (final (_, a) in placed) a];
}
