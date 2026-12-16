import 'package:core/foundation_values.dart' show BoardSide, valuationSide;
import 'package:core/fx/fixed_point.dart'
    show rateScale, roundedBigQuotient, scaledRate;
import 'package:core/money/money.dart' show Currency;
import 'package:core/money/price.dart' show timesPrice;
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/services/dated_worth.dart'
    show datedWorth;
import 'package:kernel/kernel.dart' show wholeUnits;

// The copies ARC-06 gathered into one, as they were before (caad79c):
// kept here only for the property tests that show the one source gives
// what each gave.

/// `BalanceService.netWorth` before: the shares at `sharesOn` of the day
/// (today's shares) rather than the shares then counted.
NetWorth oldNetWorth(Ledger ledger, DateTime day) {
  final holdings = ledger.holdings;
  var invested = 0;
  for (final h in holdings.every) {
    invested +=
        datedWorth(
          holdings: holdings,
          market: ledger.marketData,
          code: h.code,
          day: day,
          counted: holdings.sharesCountedOn(h.code, day),
        ) ??
        timesPrice(holdings.sharesOn(h.code, day), h.price);
  }
  var saved = 0;
  var lent = 0;
  var owed = 0;
  final heldBy = <String, int>{};
  final owedBy = <String, int>{};
  for (final a in ledger.accounts.all) {
    if (!a.inNetWorth) continue;
    final worth = oldWorthOn(ledger, a, day);
    if (worth < 0) {
      owed -= worth;
      owedBy[a.id] = -worth;
    } else if (a.kind == AccountKind.receivable) {
      lent += worth;
      if (worth > 0) heldBy[a.id] = worth;
    } else {
      saved += worth;
      if (worth > 0) heldBy[a.id] = worth;
    }
  }
  return NetWorth(
    saved: saved,
    invested: invested,
    lent: lent,
    owed: owed,
    heldBy: heldBy,
    owedBy: owedBy,
  );
}

/// `BalanceService.worthOf(a, until: day)` before, with the conversion
/// arithmetic the market repository kept.
int oldWorthOn(Ledger ledger, Account a, DateTime day) {
  final held = ledger.balanceService.balance(a.id, until: day);
  return oldValueAtHomeOn(ledger.marketData, held, a.currency, day) ?? 0;
}

/// `BalanceService.worthOf(a)` before: at today's board as the rates map
/// keeps it, not the dated table.
int oldWorthToday(Ledger ledger, Account a) {
  final held = ledger.balanceService.balance(a.id);
  return oldValueAtHome(ledger.marketData, held, a.currency) ?? 0;
}

/// `BalanceService.assets` before.
int oldAssets(Ledger ledger) => oldNetWorth(ledger, ledger.today).held;

/// `BalanceService.cardDebt` before.
int oldCardDebt(Ledger ledger) => _oldOwed(ledger, AccountKind.card);

/// `BalanceService.loanDebt` before.
int oldLoanDebt(Ledger ledger) => _oldOwed(ledger, AccountKind.loan);

int _oldOwed(Ledger ledger, AccountKind kind) {
  var total = 0;
  for (final MapEntry(key: id, value: owed) in oldNetWorth(
    ledger,
    ledger.today,
  ).owedBy.entries) {
    if (ledger.accounts.byId(id)?.kind == kind) total += owed;
  }
  return total;
}

/// The journal's `appValuer` before: its own copy of the valuation of
/// shares on a day.
int? oldValuer(Ledger ledger, String unit, BigInt amount, DateTime day) {
  final holdings = ledger.holdings;
  return switch (holdings.everByCode(unit)) {
    final h? =>
      datedWorth(
            holdings: holdings,
            market: ledger.marketData,
            code: unit,
            day: day,
            counted: wholeUnits(amount),
          ) ??
          timesPrice(
            holdings.inTodaysShares(unit, day, wholeUnits(amount)),
            h.price,
          ),
    null => oldValueAtHomeOn(ledger.marketData, amount.toInt(), unit, day) ?? 0,
  };
}

// ---- MarketDataRepository's arithmetic before (currency-fx) ----

const _home = Currency.ntd;

int _unit(String currency) =>
    BigInt.from(10).pow(Currency.scaleOf(currency)).toInt();

int? oldAtRate(int minor, String currency, double? rate) {
  if (currency == _home) return minor;
  if (rate == null) return null;
  return roundedBigQuotient(
    BigInt.from(minor) * scaledRate(rate),
    BigInt.from(_unit(currency) * rateScale),
  );
}

int? oldConverted(
  int amount,
  String from,
  String to,
  double? Function(String currency) rateOf, {
  required double? Function(String currency) into,
}) {
  if (from == to) return amount;
  if (to == _home) return oldAtRate(amount, from, rateOf(from));
  final intoRate = into(to);
  if (intoRate == null || intoRate <= 0) return null;
  final BigInt fromRate;
  if (from == _home) {
    fromRate = BigInt.from(rateScale);
  } else {
    final rate = rateOf(from);
    if (rate == null) return null;
    fromRate = scaledRate(rate);
  }
  return roundedBigQuotient(
    BigInt.from(amount) * fromRate * BigInt.from(_unit(to)),
    BigInt.from(_unit(from)) * scaledRate(intoRate),
  );
}

int? oldToHome(MarketDataReader m, int minor, String currency) =>
    oldAtRate(minor, currency, m.rates[currency]);

int? oldValueAtHome(MarketDataReader m, int balance, String currency) =>
    oldAtRate(balance, currency, switch (valuationSide(balance)) {
      BoardSide.buying => m.rates[currency],
      BoardSide.selling => m.sellRates[currency] ?? m.rates[currency],
    });

int? oldConvert(MarketDataReader m, int amount, String from, String to) =>
    oldConverted(
      amount,
      from,
      to,
      (c) => m.rates[c],
      into: (c) => m.sellRates[c] ?? m.rates[c],
    );

int? oldToHomeOn(
  MarketDataReader m,
  int minor,
  String currency,
  DateTime day,
) => oldAtRate(minor, currency, m.rateOn(currency, day)?.figure);

int? oldValueAtHomeOn(
  MarketDataReader m,
  int balance,
  String currency,
  DateTime day,
) {
  final buying = m.rateOn(currency, day)?.figure;
  return oldAtRate(balance, currency, switch (valuationSide(balance)) {
    BoardSide.buying => buying,
    BoardSide.selling =>
      m.rateOn(currency, day, side: BoardSide.selling)?.figure ?? buying,
  });
}

int? oldConvertOn(
  MarketDataReader m,
  int amount,
  String from,
  String to,
  DateTime day,
) => oldConverted(
  amount,
  from,
  to,
  (c) => m.rateOn(c, day)?.figure,
  into: (c) =>
      m.rateOn(c, day, side: BoardSide.selling)?.figure ??
      m.rateOn(c, day)?.figure,
);
