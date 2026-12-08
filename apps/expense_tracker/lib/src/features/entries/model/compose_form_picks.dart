import '../../../core/ledger/ledger.dart';
import 'compose_form.dart';

// What the person picked themselves on a tab, which a merchant picked
// after leaves as it is (ENT-05).

final _accountPicked = Expando<bool>('accountPicked');
final _categoryPicked = Expando<bool>('categoryPicked');

extension Picks on ComposeForm {
  /// Whether the person picked the category on this tab.
  bool get categoryPicked => _categoryPicked[this] ?? false;
  set categoryPicked(bool picked) => _categoryPicked[this] = picked;

  /// Whether the person picked the account on this tab: kept with a form
  /// put aside, and picked again when it comes back (review 109, R109-4).
  bool get accountPicked => _accountPicked[this] ?? false;
  set accountPicked(bool picked) => _accountPicked[this] = picked;

  /// An account the person picked: kept when a merchant is picked after.
  void pickAccount(String id) {
    account = id;
    _accountPicked[this] = true;
  }

  /// A fresh tab: nothing picked yet.
  void forgetPicks() {
    _accountPicked[this] = false;
    _categoryPicked[this] = false;
  }

  /// A merchant picked: on a new entry, the category it was last filed
  /// under comes with it (unless split), and the account it was paid
  /// from, while that account is open and in the same currency. An
  /// account or category the person already picked stays (ENT-05).
  void pickMerchant(String name) {
    merchant = name;
    if (editing != null) return;
    final last = ledger.entryQueryService.lastAt(name);
    if (last == null) return;
    if (parts == null && !categoryPicked) category = last.category;
    if (!accountPicked) _accountFrom(last);
  }

  /// [entry]'s account, when it is open and keeps the same currency as
  /// the one chosen, so an amount typed stays in its unit.
  void _accountFrom(Entry entry) {
    final open = {for (final a in ledger.accounts.open) a.id};
    if (!open.contains(entry.account)) return;
    if (ledger.account(entry.account).currency != currency) return;
    account = entry.account;
  }
}
