import 'package:core/foundation_values.dart' show Currency;
import 'package:core/money/power_of_ten.dart';
import 'package:core/money/rounded_divide.dart';

import '../../../core/ledger/ledger.dart';
import 'compose_form.dart';

// What the person picked themselves on a tab, which a merchant picked
// after leaves as it is; and what they typed, as the account changes.

final _accountPicked = Expando<bool>('accountPicked');
final _categoryPicked = Expando<bool>('categoryPicked');
final _startedFrom = Expando<Entry>('startedFrom');

/// What of a form the account it is on has a say in.
typedef _Stood = ({
  String account,
  String to,
  int amount,
  List<(String, int)>? lent,
  int? home,
  int? received,
});

/// How a form stood before its account was changed, and the amount and
/// shares it was left with, which tell whether that still holds.
final _stood = Expando<({_Stood was, int amount, List<(String, int)>? lent})>(
  'stood',
);

extension Picks on ComposeForm {
  /// Whether the person picked the category on this tab.
  bool get categoryPicked => _categoryPicked[this] ?? false;
  set categoryPicked(bool picked) => _categoryPicked[this] = picked;

  /// Whether the person picked the account on this tab: kept with a form
  /// put aside, and picked again when it comes back.
  bool get accountPicked => _accountPicked[this] ?? false;
  set accountPicked(bool picked) => _accountPicked[this] = picked;

  /// The accounts to pay from or receive into, the last used first. Loans
  /// and what others owe are left to 轉帳 and 代墊, and those archived are
  /// not offered, but for [own], the ones the entry is or was kept on.
  List<Account> accountChoices({Set<String> own = const {}}) =>
      accountsByLastUse([
        for (final a in ledger.accounts.all)
          if (own.contains(a.id) ||
              (!a.archived &&
                  a.kind != AccountKind.loan &&
                  a.kind != AccountKind.receivable))
            a,
      ], ledger.entryQueryService.lastUsedOn);

  /// An account the person picked: kept when a merchant is picked after.
  void pickAccount(String id) => moveAccount(() {
    account = id;
    _accountPicked[this] = true;
  });

  /// Makes [change], which puts the entry on another account, or a
  /// transfer on another end. What was typed stays the number it reads
  /// as: 50 on an NT\$ account is USD 50.00 on a US\$ one, never its 50
  /// smallest units, USD 0.50. A currency of fewer decimals rounds it,
  /// halves away from zero.
  ///
  /// The worth at home and what a transfer delivers, typed for the account
  /// left, are worked out afresh. Gone back to with nothing else typed,
  /// the account finds its amount and both of these as they stood; picked
  /// again, it changes nothing.
  void moveAccount(void Function() change) {
    final (from, into) = (account, to);
    final was = _standing;
    change();
    if (account == from && to == into) return;
    if (account == was.account && to == was.to) {
      amount = was.amount;
      lent = was.lent;
      home = was.home;
      received = was.received;
      _stood[this] = null;
      return;
    }
    home = null;
    received = null;
    // A trade's amount is its shares at their price, typed in neither.
    if (!trading) _keepNumber(was);
    _stood[this] = (was: was, amount: amount, lent: lent);
  }

  /// The form before only its account was changed, else as it is now.
  _Stood get _standing => switch (_stood[this]) {
    (:final was, :final amount, :final lent)
        when amount == this.amount && identical(lent, this.lent) =>
      was,
    _ => (
      account: account,
      to: to,
      amount: amount,
      lent: lent,
      home: home,
      received: received,
    ),
  };

  /// Writes the amount and shares typed on the account of [was] in the
  /// decimals of the one chosen now.
  void _keepNumber(_Stood was) {
    final kept = Currency.scaleOf(currency);
    final typed = Currency.scaleOf(ledger.account(was.account).currency);
    int inScale(int minor) => kept >= typed
        ? minor * powerOfTen(kept - typed)
        : roundedDivide(
            BigInt.from(minor),
            BigInt.from(powerOfTen(typed - kept)),
          ).toInt();
    final value = inScale(was.amount);
    if (value == amount) return;
    final shares = lent;
    setAmount(value);
    // Even shares followed the amount; those typed are numbers too.
    if (shares != null && identical(lent, shares)) {
      lent = [
        for (final (person, share) in was.lent!) (person, inScale(share)),
      ];
    }
  }

  /// The usual entry last tapped: what it filled in, another tapped after
  /// it takes the place of, while what the person typed stays.
  Entry? get startedFrom => _startedFrom[this];
  set startedFrom(Entry? entry) => _startedFrom[this] = entry;

  /// Whether the person typed the amount themselves.
  bool get amountTyped =>
      amount != 0 && _standing.amount != startedFrom?.amount;

  /// A fresh tab: nothing picked yet.
  void forgetPicks() {
    _accountPicked[this] = false;
    _categoryPicked[this] = false;
    _startedFrom[this] = null;
    _stood[this] = null;
  }

  /// A merchant picked: on a new entry, the category it was last filed
  /// under comes with it (unless split), and the account it was paid
  /// from, while that account is open and, with an amount typed, in the
  /// same currency. An account or category the person already picked
  /// stays.
  void pickMerchant(String name) {
    merchant = name;
    if (editing != null) return;
    final last = ledger.nameService.lastAt(name);
    if (last == null) return;
    if (parts == null && !categoryPicked) category = last.category;
    if (!accountPicked) _accountFrom(last);
  }

  /// [entry]'s account, when it is open and an amount typed would stay in
  /// its unit there.
  void _accountFrom(Entry entry) {
    final open = {for (final a in ledger.accounts.open) a.id};
    if (!open.contains(entry.account)) return;
    final code = ledger.account(entry.account).currency;
    if (amount != 0 && code != currency) return;
    account = entry.account;
  }
}
