import '../journal/store.dart';
import '../model/accounts.dart';
import '../model/day.dart';
import '../model/ids.dart';
import '../model/posting.dart';
import 'balance_sheet.dart';
import 'contributions.dart';

/// A period's income and spending by account, in the book's own
/// currency, income as positive figures. [foreign] holds the income and
/// spending postings in another currency, which the totals leave out
/// rather than mix in.
typedef PeriodReport = ({
  Map<AccountId, int> income,
  Map<AccountId, int> spending,
  int incomeTotal,
  int spendingTotal,
  List<(AccountId, CurrencyCode, int)> foreign,
});

/// Net worth at a day: each counted asset and liability valued in the
/// book's own currency; [unvalued] are those no valuer could price.
typedef NetWorth = ({
  int assets,
  int liabilities,
  int net,
  Map<AccountId, int> values,
  List<AccountId> unvalued,
});

/// One lot of a holding: its [sub] key, quantity and what it cost.
typedef LotSum = ({String sub, BigInt quantity, int amount});

/// Every figure, read from postings alone: it never sees an intent.
final class BookReader {
  BookReader(this._store, this.accounts, this._contributions, this.home);

  final PostingStore _store;
  final AccountTree accounts;
  final Contributions _contributions;

  /// The currency the book is kept in.
  final CurrencyCode home;

  /// The balance of [account] in [currency] (its own, else the book's)
  /// at the end of [until], or of all time.
  int balance(AccountId account, {Day? until, CurrencyCode? currency}) {
    final c = currency ?? accounts[account]?.currency ?? home;
    return _store.sums(until: until)[(account, c)]?.amount ?? 0;
  }

  /// Every balance at the end of [until]: one aggregate.
  AccountSums balances({Day? until}) => _store.sums(until: until);

  /// The quantity [account] holds at the end of [until].
  BigInt quantity(AccountId account, {Day? until}) {
    var total = BigInt.zero;
    for (final MapEntry(:key, :value) in _store.sums(until: until).entries) {
      if (key.$1 == account) total += value.quantity;
    }
    return total;
  }

  /// The postings on [account] in book order.
  List<Posting> postings(AccountId account, {Day? from}) =>
      _store.postingsOf(account, from: from);

  /// What the postings on [account] add up to on each day, in day order;
  /// from [from] to [until], each counted, when given.
  List<(Day, int)> daySums(AccountId account, {Day? from, Day? until}) =>
      _store.daySums(account, from: from, until: until);

  /// Every posting of [intent]: its other legs tell where money came
  /// from or went.
  List<Posting> legs(IntentId intent) => _store.postingsOfIntent(intent);

  /// What [account] holds by sub key at the end of [until], in [currency]
  /// (its own, else the book's): a holding's lots, oldest first, those
  /// with nothing left out; or gains by stock.
  List<LotSum> bySub(AccountId account, {Day? until, CurrencyCode? currency}) {
    final c = currency ?? accounts[account]?.currency ?? home;
    return [
      for (final MapEntry(:key, :value)
          in _store.subSums(account, until: until).entries)
        if (key.$2 == c && !isNoSum(value))
          (sub: key.$1, quantity: value.quantity, amount: value.amount),
    ];
  }

  /// What every currency's postings come to: zero in each, in a sound
  /// book.
  Map<CurrencyCode, int> trialBalance() {
    final total = <CurrencyCode, int>{};
    for (final MapEntry(:key, :value) in _store.sums().entries) {
      total[key.$2] = (total[key.$2] ?? 0) + value.amount;
    }
    return total;
  }

  /// Income and spending from [from] to [to], each counted.
  PeriodReport period(Day from, Day to) {
    final income = <AccountId, int>{};
    final spending = <AccountId, int>{};
    final foreign = <(AccountId, CurrencyCode, int)>[];
    for (final MapEntry(:key, :value)
        in _store.sums(from: from, until: to).entries) {
      final (id, currency) = key;
      final account = accounts[id];
      if (account == null || !account.cls.isFlow) continue;
      if (value.amount == 0 || !account.inFlowReports) continue;
      if (currency != home) {
        foreign.add((id, currency, value.amount));
      } else if (account.cls == AccountClass.income) {
        income[id] = (income[id] ?? 0) - value.amount;
      } else {
        spending[id] = (spending[id] ?? 0) + value.amount;
      }
    }
    int total(Map<AccountId, int> by) => by.values.fold(0, (a, b) => a + b);
    return (
      income: income,
      spending: spending,
      incomeTotal: total(income),
      spendingTotal: total(spending),
      foreign: foreign,
    );
  }

  /// The month [day] falls in.
  PeriodReport month(Day day) => period(day.firstOfMonth, day.lastOfMonth);

  /// [amount] of [unit] in the book's currency, by the first valuer that
  /// knows it.
  int? toHome(String unit, BigInt amount, Day asOf) {
    if (unit == home.value) return amount.toInt();
    for (final valuer in _contributions.of(valuers)) {
      final value = valuer(unit, amount, asOf);
      if (value != null) return value;
    }
    return null;
  }

  /// Net worth at the end of [asOf]: a holding is worth its quantity at
  /// a valuer's price, else what it cost.
  NetWorth netWorth(Day asOf) {
    final values = <AccountId, int>{};
    final unvalued = <AccountId>[];
    for (final MapEntry(:key, :value) in _store.sums(until: asOf).entries) {
      final (id, currency) = key;
      final account = accounts[id];
      if (account == null || !account.inNetWorth) continue;
      if (!account.cls.isBalanceSheet) continue;
      final commodity = account.commodity;
      final market = commodity == null
          ? null
          : toHome(commodity, value.quantity, asOf);
      final worth =
          market ?? toHome(currency.value, BigInt.from(value.amount), asOf);
      if (worth == null) {
        if (value.amount != 0) unvalued.add(id);
        continue;
      }
      values[id] = (values[id] ?? 0) + worth;
    }
    var assets = 0;
    var liabilities = 0;
    for (final MapEntry(:key, :value) in values.entries) {
      if (accounts[key]!.cls == AccountClass.asset) {
        assets += value;
      } else {
        liabilities -= value;
      }
    }
    return (
      assets: assets,
      liabilities: liabilities,
      net: assets - liabilities,
      values: values,
      unvalued: unvalued,
    );
  }

  /// The balance sheet at the end of [asOf], by the modules' claims
  /// ([sheetClaims]); each account valued as [netWorth] values it.
  BalanceSheet balanceSheet(Day asOf) {
    final worth = netWorth(asOf);
    final claims = _contributions.owned(sheetClaims);
    final rows = [
      for (final (owner, claim) in claims)
        (
          owner: owner,
          claim: claim,
          worth: 0,
          accounts: <AccountId>[],
          unvalued: <AccountId>[],
        ),
    ];
    var unclaimedWorth = 0;
    final unclaimed = <AccountId>[];
    final unclaimedUnvalued = <AccountId>[];
    final contested = <AccountId, List<String>>{};
    final unpriced = worth.unvalued.toSet();
    // Every account of the sheet, not only those with a sum: one just
    // opened is in its row at nothing, one no valuer prices is named.
    for (final account in accounts.all) {
      if (!account.inNetWorth || !account.cls.isBalanceSheet) continue;
      final id = account.id;
      final valued = worth.values[id];
      final unvalued = valued == null && unpriced.contains(id);
      final value = valued ?? 0;
      final taking = [
        for (var i = 0; i < rows.length; i++)
          if (rows[i].claim.claims(account)) i,
      ];
      if (taking.isEmpty) {
        unclaimedWorth += value;
        (unvalued ? unclaimedUnvalued : unclaimed).add(id);
        continue;
      }
      if (taking.length > 1) {
        contested[id] = [for (final i in taking) rows[i].claim.row];
      }
      final first = rows[taking.first];
      if (unvalued) {
        first.unvalued.add(id);
        continue;
      }
      rows[taking.first] = (
        owner: first.owner,
        claim: first.claim,
        worth: first.worth + value,
        accounts: first.accounts..add(id),
        unvalued: first.unvalued,
      );
    }
    return (
      rows: [
        for (final r in rows)
          (
            owner: r.owner,
            row: r.claim.row,
            worth: r.worth,
            accounts: r.accounts,
            unvalued: r.unvalued,
          ),
      ],
      unclaimed: (
        owner: null,
        row: unclaimedRow,
        worth: unclaimedWorth,
        accounts: unclaimed,
        unvalued: unclaimedUnvalued,
      ),
      net: worth.net,
      contested: contested,
      unvalued: worth.unvalued,
    );
  }
}
