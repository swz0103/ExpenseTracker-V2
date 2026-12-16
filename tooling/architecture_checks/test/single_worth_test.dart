import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// ARC-06: `balance-net-worth` and `currency-fx` (tooling/rules/owners.yaml)
/// are each worked out in one place. What would write a second copy is
/// asked for by name, and only the owner, or a reader that only passes
/// the question on, names it.
void main() {
  final root = p.normalize(p.join(Directory.current.path, '..', '..'));

  /// Every Dart file of a library of the repository, by its path from
  /// [root]; tests and generated code are not.
  Map<String, String> libraries() => {
    for (final top in ['apps', 'modules', 'packages', 'infrastructure'])
      for (final f in Directory(p.join(root, top)).listSync(recursive: true))
        if (f is File &&
            f.path.endsWith('.dart') &&
            !f.path.endsWith('.g.dart') &&
            p.split(p.relative(f.path, from: root)).contains('lib') &&
            !p.split(f.path).contains('.dart_tool'))
          p.relative(f.path, from: root).replaceAll(r'\', '/'): f
              .readAsStringSync(),
  };

  final code = libraries();

  /// The files of [code] whose code, comments aside, matches [pattern],
  /// other than [allowed].
  List<String> using(RegExp pattern, Set<String> allowed) => [
    for (final MapEntry(key: path, value: text) in code.entries)
      if (!allowed.contains(path) &&
          text
              .split('\n')
              .where((l) => !l.trimLeft().startsWith('//'))
              .any(pattern.hasMatch))
        path,
  ];

  const fx = 'packages/core/lib/fx/';
  const app = 'apps/expense_tracker/lib/src/core/ledger/';

  test('the conversion arithmetic is core\'s alone (currency-fx)', () {
    expect(
      using(RegExp(r'\b(scaledRate|roundedBigQuotient)\('), {
        '${fx}fixed_point.dart',
        '${fx}conversion.dart',
      }),
      isEmpty,
    );
    // A rate's steps: the arithmetic, and the decimals a rate is shown
    // with (design's amount.dart), no sum.
    expect(
      using(RegExp(r'\brateScale\b'), {
        '${fx}fixed_point.dart',
        '${fx}conversion.dart',
        'packages/design/lib/display/amount.dart',
      }),
      isEmpty,
    );
    // Which side of the board a balance is valued at (D59).
    expect(
      using(RegExp(r'\bvaluationSide\('), {
        'packages/core/lib/src/foundation_values/fx.dart',
        '${fx}conversion.dart',
      }),
      isEmpty,
    );
  });

  test('an account is valued at home in one place (balance-net-worth)', () {
    // BalanceService.worthOf / ratedWorthOf / netWorth value an account;
    // the journal's valuer values a currency it holds; the repository
    // and its tracked reader only answer.
    expect(
      using(RegExp(r'\bvalueAtHome(On)?\('), {
        '${app}services/balance_service.dart',
        '${app}journal/valuation.dart',
        '${app}repositories/market_data_repository.dart',
        '${app}services/tracked_readers.dart',
        // The arithmetic itself.
        '${fx}conversion.dart',
      }),
      isEmpty,
    );
  });

  test('the market data converts at a day\'s rate only (D58)', () {
    // An undated toHome / valueAtHome / convert read the rates map alone:
    // a currency only the dated table still kept was valued apart from
    // net worth (recurring's worth, WP9-E2). Every conversion it answers
    // takes a day, and the rate of that day by rateOn.
    final market = code['${app}repositories/market_data_repository.dart']!;
    expect(
      RegExp(r'\bint\? (toHome|valueAtHome|convert)\(').hasMatch(market),
      isFalse,
    );
    expect(market, contains('int? toHomeOn('));
  });

  test('shares held on a day are valued in one place (balance-net-worth)', () {
    // sharesWorth: the net worth's and the journal's.
    expect(
      using(RegExp(r'\b(datedWorth|inTodaysShares)\('), {
        '${app}services/dated_worth.dart',
        '${app}repositories/holding_repository.dart',
        '${app}portfolio.dart',
        '${app}services/tracked_readers.dart',
      }),
      isEmpty,
    );
    expect(
      using(RegExp(r'\bsharesWorth\('), {
        '${app}services/dated_worth.dart',
        '${app}services/balance_service.dart',
        '${app}journal/valuation.dart',
      }),
      isEmpty,
    );
  });

  test('what is held and owed is summed by the one net worth alone', () {
    // BalanceService.assets, cardDebt and loanDebt summed it again
    // (review 32, 4.1): netWorth(day).held and owedBy say it.
    final service = code['${app}services/balance_service.dart']!;
    expect(
      RegExp(r'\bget (assets|cardDebt|loanDebt)\b').hasMatch(service),
      isFalse,
    );
  });

  test('the reading sees the files it guards', () {
    expect(code, contains('${fx}conversion.dart'));
    expect(code, contains('${app}services/balance_service.dart'));
    expect(code, contains('${app}services/dated_worth.dart'));
  });
}
