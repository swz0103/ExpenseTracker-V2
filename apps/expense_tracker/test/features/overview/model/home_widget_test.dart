import 'dart:convert';
import 'dart:io';

import 'package:expense_tracker/src/core/ledger/persistence/ledger_data_source.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/overview/model/overview_settings.dart';
import 'package:expense_tracker/src/core/platform/preference_choices.dart';
import 'package:expense_tracker/src/features/overview/model/home_widget.dart';
import 'package:core/time/utc_days.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:expense_tracker/src/features/overview/ui/overview.dart'
    show widgetBookOf;

import 'dart:math';

import 'package:core/foundation_values.dart'
    show BusinessDate, YearMonth, startOfWeek, weekdayIndex;
import 'package:design/display/amount.dart';
import 'package:expense_tracker/design_system/display/status.dart';
import 'package:expense_tracker/src/core/messages/widget_messages.dart';
import 'package:ledger_budgets/ledger_budgets.dart';

/// Keeps nothing.
final class _Nowhere implements LedgerDataSource {
  @override
  Future<void> keep(WriteBatch batch) async {}

  @override
  Future<Ledger> load() => throw UnimplementedError();
}

void main() {
  _onePass();
  final day = DateTime.utc(2026, 10, 20);

  Ledger book({List<Budget> budgets = const []}) => Ledger(
    today: day,
    accounts: const [Account('bank', '銀行', AccountKind.bank, 100000)],
    categories: [Category('飲食', 'food', 0xFF5C9A83)],
    entries: [
      Entry(
        id: 'rent',
        date: day,
        type: EntryType.expense,
        amount: 12345,
        account: 'bank',
        category: '飲食',
      ),
    ],
    holdings: const [],
    budgets: budgets,
    recurring: const [],
    dataSource: _Nowhere(),
  );

  const total = Budget(allSpending, 20000);

  test('the widget hears its topics and 隱藏金額, not the market', () {
    final ledger = book();
    var heard = 0;
    widgetBookOf(ledger).addListener(() => heard++);
    ledger.holdingCommands.setMarket(
      holdings: const [],
      moves: const {},
      rates: const {'USD': 32.0},
    );
    expect(heard, 0, reason: 'a new rate moves no figure of the widget');
    ledger.budgetCommands.setBudget('飲食', 10000);
    expect(heard, greaterThan(0));
    final before = heard;
    ledger.amounts.toggle();
    expect(heard, greaterThan(before));
  });

  test('shares bought are in its figures when the whole budget counts '
      'them', () {
    final ledger = book(budgets: [total]);
    final bought = Entry(
      id: 'bought',
      date: day,
      type: EntryType.buy,
      amount: 900,
      fee: 20,
      account: 'bank',
      category: investmentCategory,
      holding: '2330',
      shares: 1,
    );
    Map<String, Object?> shown() =>
        widgetSnapshot(widgetBookOf(ledger), WidgetFigures.amounts)!;
    final before = shown();
    ledger.entryCommands.add(bought);
    expect(shown()['figure'], before['figure']);
    final spent = ledger.reportService.expense(day.year, day.month);
    ledger.budgetCommands.setBudget(allSpending, 20000, investing: true);
    expect(shown()['figure'], groupDigits(spent + 920));
    expect(shown()['detail'], '剩 ${groupDigits(20000 - spent - 920)}');
    expect(shown()['dayDetail'], isNot(before['dayDetail']));
  });

  test('no figures are kept until chosen', () {
    expect(widgetSnapshot(widgetBookOf(book()), WidgetFigures.off), isNull);
  });

  test('what the budget leaves out is in no figure of it, and the month is '
      'then not called 支出', () {
    final ledger = book(budgets: [total]);
    ledger.entryCommands.add(
      Entry(
        id: 'snack',
        date: day,
        type: EntryType.expense,
        amount: 100,
        account: 'bank',
        category: '',
      ),
    );
    ledger.categoryCommands.leaveOutOfBudget({'飲食'});
    final shown = widgetSnapshot(widgetBookOf(ledger), WidgetFigures.amounts)!;
    expect(
      (shown['title'], shown['figure'], shown['detail'], shown['weekTotal']),
      ('10 月預算', '100', '剩 19,900', '100'),
    );
    expect(shown['dayDetail'], '今天花了 100');
  });

  test('amounts: the month spent, the budget, the pace and the week', () {
    // 2026-10-20 is a Tuesday: Sunday and Monday spent nothing, Wednesday
    // on is to come.
    expect(
      widgetSnapshot(
        widgetBookOf(book(budgets: [total])),
        WidgetFigures.amounts,
      )?..remove('ahead'),
      {
        'v': 2,
        'month': '2026-10',
        'date': '2026-10-20',
        'title': '10 月支出',
        'figure': '12,345',
        'budget': '預算 20,000',
        'detail': '剩 7,655',
        // 12,345 of 20,000 is under the 80% warning share.
        'state': 'within',
        'progress': 62,
        'pace': 65,
        'week': [0, 0, 100, -1, -1, -1, -1],
        'weekTotal': '12,345',
        'today': 2,
        'shortLabel': '10 月預算剩',
        'shortFigure': '7,655',
        // Nothing before today, twelve days left: a share of 1,666.
        'dayLabel': '今天多花了',
        'dayFigure': '10,679',
        'dayDetail': '今天花了 12,345',
        'dayProgress': 100,
        'dayState': 'near',
        'stale': {'title': '本月概況', 'figure': '—', 'detail': '打開 App 更新本月數字'},
      },
    );
    final over = widgetSnapshot(
      widgetBookOf(book(budgets: [const Budget(allSpending, 10000)])),
      WidgetFigures.amounts,
    );
    expect(over?['detail'], '超支 2,345');
    expect(over?['state'], 'over');
    expect(over?['progress'], 100);
    expect(over?['shortLabel'], '10 月超支');
    expect(over?['shortFigure'], '2,345');
    final none = widgetSnapshot(widgetBookOf(book()), WidgetFigures.amounts);
    expect(none?['detail'], '沒有設定每月總預算');
    expect(none?['state'], '');
    expect(none?['budget'], '');
    expect(none?['progress'], isNull);
    expect(none?['pace'], isNull);
    expect(none?['shortLabel'], '10 月支出');
    expect(none?['shortFigure'], '12,345');
  });

  test('each later day of the month is worked out for the widget, which '
      'does no calendar or pace maths itself', () {
    final ahead =
        widgetSnapshot(
              widgetBookOf(book(budgets: [total])),
              WidgetFigures.amounts,
            )!['ahead']!
            as Map<String, Object?>;
    // Written on Tuesday 2026-10-20: the 21st to the 31st.
    expect(ahead.keys, [for (var d = 21; d <= 31; d++) '2026-10-$d']);
    // Thursday, the same week: the days since spent nothing; 22 of 31
    // days is 70.97%, so the pace is 71.
    expect(_calendar(ahead['2026-10-22']), {
      'week': [0, 0, 100, 0, 0, -1, -1],
      'today': 4,
      'pace': 71,
      'weekTotal': '12,345',
    });
    // Wednesday of the next week: it starts empty; 28 of 31 is 90.32%.
    expect(_calendar(ahead['2026-10-28']), {
      'week': [0, 0, 0, 0, -1, -1, -1],
      'today': 3,
      'pace': 90,
      'weekTotal': '0',
    });
    expect(_calendar(ahead['2026-10-31']), {
      'week': [0, 0, 0, 0, 0, 0, 0],
      'today': 6,
      'pace': 100,
      'weekTotal': '0',
    });
    // Without a budget there is no pace mark to move.
    final none =
        widgetSnapshot(widgetBookOf(book()), WidgetFigures.amounts)!['ahead']!
            as Map<String, Object?>;
    expect((none['2026-10-22']! as Map<String, Object?>)['pace'], isNull);
    // The percentage keeps no week total, then or later.
    final percent =
        widgetSnapshot(
              widgetBookOf(book(budgets: [total])),
              WidgetFigures.percent,
            )!['ahead']!
            as Map<String, Object?>;
    expect((percent['2026-10-28']! as Map<String, Object?>)['weekTotal'], '');
  });

  group('each day ahead is what the book shows that day, a 預定 entry '
      'counted once its day comes', () {
    Entry spend(String id, DateTime date, int amount) => Entry(
      id: id,
      date: date,
      type: EntryType.expense,
      amount: amount,
      account: 'bank',
      category: '飲食',
    );

    Ledger on(DateTime today, List<Entry> entries, List<Budget> budgets) =>
        Ledger(
          today: today,
          accounts: const [Account('bank', '銀行', AccountKind.bank, 100000)],
          categories: [Category('飲食', 'food', 0xFF5C9A83)],
          entries: entries,
          holdings: const [],
          budgets: budgets,
          recurring: const [],
          dataSource: _Nowhere(),
        );

    Map<String, Object?> written(
      DateTime today,
      List<Entry> entries, {
      List<Budget> budgets = const [total],
      WidgetFigures figures = WidgetFigures.amounts,
    }) => widgetSnapshot(widgetBookOf(on(today, entries, budgets)), figures)!;

    Map<String, Object?> aheadOf(Map<String, Object?> snapshot) =>
        snapshot['ahead']! as Map<String, Object?>;

    String named(DateTime d) =>
        '${d.year}-${'${d.month}'.padLeft(2, '0')}-'
        '${'${d.day}'.padLeft(2, '0')}';

    // Written on [today], every day ahead equals the snapshot the book
    // writes on that day, all but what is said of the snapshot as a whole,
    // with and without a budget, in amounts and in percent.
    void expectEveryDayAhead(DateTime today, List<Entry> entries) {
      final last = monthEnd(today.year, today.month).day;
      for (final budgets in [
        const [total],
        const <Budget>[],
      ]) {
        for (final figures in [WidgetFigures.amounts, WidgetFigures.percent]) {
          final ahead = aheadOf(
            written(today, entries, budgets: budgets, figures: figures),
          );
          expect(ahead.keys, [
            for (var d = today.day + 1; d <= last; d++)
              named(DateTime.utc(today.year, today.month, d)),
          ]);
          for (var d = today.day + 1; d <= last; d++) {
            final that = DateTime.utc(today.year, today.month, d);
            final shown = written(
              that,
              entries,
              budgets: budgets,
              figures: figures,
            );
            expect(ahead[named(that)], {
              for (final MapEntry(:key, :value) in shown.entries)
                if (!_whole.contains(key)) key: value,
            }, reason: '${named(that)}, $figures, ${budgets.length} budget');
          }
        }
      }
    }

    test('the review\'s probe: 8,000 due on the 22nd overspends the '
        'budget that day', () {
      final entries = [
        spend('rent', day, 12345),
        spend('due', DateTime.utc(2026, 10, 22), 8000),
      ];
      final ahead = aheadOf(written(day, entries));
      expect(ahead['2026-10-21'], containsPair('figure', '12,345'));
      expect(ahead['2026-10-22'], {
        'figure': '20,345',
        'detail': '超支 345',
        'state': 'over',
        'progress': 100,
        'pace': 71,
        'week': [0, 0, 100, 0, 65, -1, -1],
        'weekTotal': '20,345',
        'today': 4,
        'shortLabel': '10 月超支',
        'shortFigure': '345',
        'dayLabel': '10 月超支',
        'dayFigure': '345',
        'dayDetail': '今天花了 8,000',
        'dayProgress': 100,
        'dayState': 'over',
      });
      expect(
        aheadOf(written(day, entries, figures: WidgetFigures.percent))['2026-'
            '10-22'],
        allOf(containsPair('figure', '已用 102%'), containsPair('detail', '超支')),
      );
      expectEveryDayAhead(day, entries);
    });

    test('within, near and over as the days come, a new week, and an '
        'income or a day after the month that never counts', () {
      expectEveryDayAhead(day, [
        spend('rent', day, 12345),
        spend('earlier', DateTime.utc(2026, 10, 3), 400),
        spend('near', DateTime.utc(2026, 10, 21), 4000),
        spend('sunday', DateTime.utc(2026, 10, 25), 2500),
        spend('over', DateTime.utc(2026, 10, 29), 3000),
        spend('november', DateTime.utc(2026, 11, 1), 9999),
        Entry(
          id: 'pay',
          date: DateTime.utc(2026, 10, 23),
          type: EntryType.income,
          amount: 50000,
          account: 'bank',
          category: '飲食',
        ),
      ]);
    });

    test('a week that began last month: its days count in the week, not '
        'the month', () {
      final first = DateTime.utc(2026, 12, 1); // a Tuesday
      final entries = [
        spend('sun', DateTime.utc(2026, 11, 29), 500),
        spend('mon', DateTime.utc(2026, 11, 30), 700),
        spend('today', first, 300),
        spend('thu', DateTime.utc(2026, 12, 3), 9000),
        spend('sunday', DateTime.utc(2026, 12, 6), 6000),
        spend('near', DateTime.utc(2026, 12, 10), 1500),
        spend('last', DateTime.utc(2026, 12, 31), 5000),
        spend('january', DateTime.utc(2027, 1, 1), 4000),
      ];
      final ahead = aheadOf(written(first, entries));
      expect(ahead['2026-12-03'], containsPair('figure', '9,300'));
      expect(ahead['2026-12-03'], containsPair('weekTotal', '10,500'));
      expect(ahead['2026-12-31'], containsPair('figure', '21,800'));
      expectEveryDayAhead(first, entries);
    });
  });

  test('percent keeps no amount at all', () {
    final snapshot = widgetSnapshot(
      widgetBookOf(book(budgets: [total])),
      WidgetFigures.percent,
    );
    expect(snapshot?['figure'], '已用 62%');
    expect(snapshot?['weekTotal'], '');
    expect(snapshot?['week'], [0, 0, 100, -1, -1, -1, -1]);
    expectNoAmount(snapshot);
    expect(
      widgetSnapshot(widgetBookOf(book()), WidgetFigures.percent)?['figure'],
      '—',
    );
  });

  test('with amounts hidden in the app, the widget keeps no amount '
      'either: nothing is written', () {
    final ledger = book(budgets: [total]);
    final widgetBook = widgetBookOf(ledger);
    expect(widgetBook.amountsHidden, isFalse);
    ledger.amounts.toggle();
    expect(widgetBook.amountsHidden, isTrue);
    expect(widgetSnapshot(widgetBook, WidgetFigures.amounts), isNull);
    ledger.amounts.toggle();
    expect(
      widgetSnapshot(widgetBook, WidgetFigures.amounts)?['figure'],
      '12,345',
    );
  });

  test('the percentage holds no amount, so hiding amounts leaves it', () {
    final ledger = book(budgets: [total]);
    ledger.amounts.toggle();
    final snapshot = widgetSnapshot(
      widgetBookOf(ledger),
      WidgetFigures.percent,
    );
    expect(snapshot?['figure'], '已用 62%');
    expectNoAmount(snapshot);
  });

  test('hiding amounts in the app takes the file with them off the phone, '
      'and showing them writes it again', () async {
    final directory = Directory.systemTemp.createTempSync('home-widget-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final file = File('${directory.path}/widget.json');
    final preferences = OverviewSettings()
      ..update(widgetFigures: WidgetFigures.amounts);
    var refreshed = 0;
    final widget = HomeWidget(
      file,
      preferences,
      refresh: () async => refreshed++,
      wait: Duration.zero,
    );
    final ledger = book(budgets: [total]);
    widget.follow(widgetBookOf(ledger));
    await widget.update();
    expect(file.readAsStringSync(), contains('12,345'));
    expect(refreshed, 1);

    // The eye is closed: the change alone is followed.
    ledger.amounts.toggle();
    await Future<void>.delayed(Duration.zero);
    await widget.update();
    expect(file.existsSync(), isFalse, reason: 'no amount left on disk');
    expect(refreshed, 2);
    expect(
      [for (final f in directory.listSync()) f.path],
      isEmpty,
      reason: 'nor in a file left beside it',
    );

    ledger.amounts.toggle();
    await Future<void>.delayed(Duration.zero);
    await widget.update();
    expect(file.readAsStringSync(), contains('12,345'));
    expect(refreshed, 3);
    widget.stop();
  });

  group('一鍵記: what is recorded again and again', () {
    Ledger often({int times = 3}) => Ledger(
      today: day,
      accounts: const [Account('bank', '銀行', AccountKind.bank, 100000)],
      categories: [Category('飲食', 'food', 0xFF5C9A83)],
      entries: [
        for (var i = 0; i < times; i++)
          Entry(
            id: 'breakfast-$i',
            date: day.subtract(Duration(days: i)),
            type: EntryType.expense,
            amount: 65,
            account: 'bank',
            category: '飲食',
            merchant: '早餐店',
          ),
      ],
      holdings: const [],
      budgets: const [total],
      recurring: const [],
      dataSource: _Nowhere(),
    );

    test('no shop is written unless a widget lists them', () {
      final snapshot = widgetSnapshot(
        widgetBookOf(often()),
        WidgetFigures.amounts,
      );
      expect(jsonEncode(snapshot), isNot(contains('早餐店')));
      expect(snapshot, isNot(contains('usual')));
    });

    test('it is beside the month\'s figures, each way of showing them', () {
      final book = widgetBookOf(often());
      final amounts = widgetSnapshot(
        book,
        WidgetFigures.amounts,
        listsUsual: true,
      );
      expect(amounts?['figure'], '195');
      expect(_amountsOf(amounts), ['65']);
      // The share alone: the shop without its amount.
      final percent = widgetSnapshot(
        book,
        WidgetFigures.percent,
        listsUsual: true,
      );
      expect(percent?['figure'], '已用 1%');
      expect(_amountsOf(percent), ['']);
      expect(jsonEncode(percent?['usual']), isNot(contains('65')));
    });

    test('with no figures shown it is all there is, without amounts', () {
      final ledger = often();
      final off = widgetSnapshot(
        widgetBookOf(ledger),
        WidgetFigures.off,
        listsUsual: true,
      );
      expect(off?.keys, ['v', 'usual']);
      expect(_amountsOf(off), ['']);
      ledger.amounts.toggle();
      expect(
        widgetSnapshot(
          widgetBookOf(ledger),
          WidgetFigures.amounts,
          listsUsual: true,
        ),
        off,
      );
    });

    test('the phone is asked before each writing, and one taken off the '
        'home screen takes the shops off the disk', () async {
      final directory = Directory.systemTemp.createTempSync('home-widget-');
      addTearDown(() => directory.deleteSync(recursive: true));
      final file = File('${directory.path}/widget.json');
      var placed = false;
      final widget = HomeWidget(
        file,
        OverviewSettings(),
        refresh: () async {},
        listsUsual: () async => placed,
        wait: Duration.zero,
      );
      widget.follow(widgetBookOf(often()));
      await widget.update();
      expect(file.existsSync(), isFalse);
      placed = true;
      await widget.update(again: true);
      expect(file.readAsStringSync(), contains('早餐店'));
      placed = false;
      await widget.update(again: true);
      expect(file.existsSync(), isFalse);
      widget.stop();
    });
  });

  test('coming back tells the widget though nothing changed: what was '
      'recorded with a tap is in the book now', () async {
    final directory = Directory.systemTemp.createTempSync('home-widget-');
    addTearDown(() => directory.deleteSync(recursive: true));
    var refreshed = 0;
    final widget = HomeWidget(
      File('${directory.path}/widget.json'),
      OverviewSettings(),
      refresh: () async => refreshed++,
      wait: Duration.zero,
    );
    widget.follow(widgetBookOf(book()));
    await widget.update();
    expect(refreshed, 1);
    await widget.update();
    expect(refreshed, 1);
    await widget.update(again: true);
    expect(refreshed, 2);
    widget.stop();
  });

  test('the file follows the choice, and the widget is told', () async {
    final directory = Directory.systemTemp.createTempSync('home-widget-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final file = File('${directory.path}/widget.json')
      ..writeAsStringSync('{"left":"by an earlier run"}');
    final preferences = OverviewSettings();
    var refreshed = 0;
    final widget = HomeWidget(
      file,
      preferences,
      refresh: () async => refreshed++,
      wait: Duration.zero,
    );
    final ledger = book(budgets: [total]);
    widget.follow(widgetBookOf(ledger));
    await widget.update();
    // Nothing chosen: the earlier file is removed.
    expect(file.existsSync(), isFalse);
    expect(refreshed, 1);

    preferences.update(widgetFigures: WidgetFigures.amounts);
    await widget.update();
    expect(
      jsonDecode(file.readAsStringSync()),
      containsPair('figure', '12,345'),
    );
    expect(refreshed, 2);
    // Unchanged: not written or told again.
    await widget.update();
    expect(refreshed, 2);

    widget.stop();
  });
}

/// The amounts of 一鍵記 in [snapshot].
List<Object?> _amountsOf(Map<String, Object?>? snapshot) => [
  for (final item
      in (snapshot!['usual']! as Map<String, Object?>)['items']! as List)
    (item as Map<String, Object?>)['amount'],
];

/// What is said of the snapshot as a whole rather than of a day.
const _whole = {'v', 'month', 'date', 'title', 'budget', 'ahead', 'stale'};

/// The calendar of a day ahead: its week, its place in it, the pace mark
/// and the week's total.
Map<String, Object?> _calendar(Object? day) => {
  for (final key in const ['week', 'today', 'pace', 'weekTotal'])
    key: (day! as Map<String, Object?>)[key],
};

// The snapshot reads each day of the month once. What
// it writes must be what it wrote when every day ahead read its own week:
// [_before] is the snapshot as it was before that change, kept here only
// to be compared with.

/// [snapshot] without today's own figures, which [_before] never had
/// (widget_today_test.dart).
Map<String, Object?>? _withoutDay(Map<String, Object?>? snapshot) =>
    snapshot == null
    ? null
    : {
        for (final MapEntry(:key, :value) in snapshot.entries)
          if (!key.startsWith('day'))
            key: key == 'ahead'
                ? {
                    for (final day in (value! as Map<String, Object?>).entries)
                      day.key: _withoutDay(day.value! as Map<String, Object?>),
                  }
                : value,
      };

/// The one-pass snapshot against [_before].
void _onePass() {
  Entry spend(String id, DateTime date, int amount) => Entry(
    id: id,
    date: date,
    type: EntryType.expense,
    amount: amount,
    account: 'bank',
    category: '飲食',
  );

  // Spending on many days of two months and the month before's last
  // week, several entries on one day; those after the day written are
  // 預定 until their day.
  final entries = [
    for (final (i, (m, d, amount)) in const [
      (9, 27, 700),
      (9, 28, 300),
      (9, 30, 1200),
      (10, 1, 450),
      (10, 1, 50),
      (10, 3, 9000),
      (10, 7, 120),
      (10, 12, 3300),
      (10, 18, 80),
      (10, 20, 2500),
      (10, 22, 8000),
      (10, 25, 640),
      (10, 31, 999),
      (11, 1, 100),
      (11, 2, 4000),
      (11, 15, 250),
      (11, 29, 7000),
      (11, 30, 30),
    ].indexed)
      spend('e$i', DateTime.utc(2026, m, d), amount),
  ];

  Ledger on(DateTime today, List<Budget> budgets) => Ledger(
    today: today,
    accounts: const [Account('bank', '銀行', AccountKind.bank, 100000)],
    categories: [Category('飲食', 'food', 0xFF5C9A83)],
    entries: entries,
    holdings: const [],
    budgets: budgets,
    recurring: const [],
    dataSource: _Nowhere(),
  );

  test('the snapshot read in one pass is the snapshot read day by day, '
      'every day of two months, each way of showing it', () {
    var compared = 0;
    for (final budgets in [
      const [Budget(allSpending, 20000)],
      const [Budget(allSpending, 15000)],
      // A carry from September: the widget reads
      // the whole budget as wholeBudget does, a carry in included.
      const [Budget(allSpending, 4000, carry: true)],
      const <Budget>[],
    ]) {
      for (final month in [10, 11]) {
        final last = monthEnd(2026, month).day;
        for (var d = 1; d <= last; d++) {
          final book = widgetBookOf(on(DateTime.utc(2026, month, d), budgets));
          for (final figures in WidgetFigures.values) {
            expect(
              _withoutDay(widgetSnapshot(book, figures)),
              _before(book, budgets, figures),
              reason: '2026-$month-$d, $figures, $budgets',
            );
            compared++;
          }
        }
      }
    }
    expect(compared, 4 * (31 + 30) * WidgetFigures.values.length);
  });
}

Map<String, Object?>? _before(
  WidgetBook book,
  List<Budget> budgets,
  WidgetFigures figures,
) {
  if (figures == WidgetFigures.off) return null;
  if (figures == WidgetFigures.amounts && book.amountsHidden) return null;
  final today = book.today;
  final m = today.month;
  final written = BusinessDate.of(today);
  final whole = _wholeBudget(budgets);
  final allowance = whole == null
      ? null
      : book.budgetService.allowance(whole, today.year, today.month);
  final hasBudget = allowance != null && allowance > 0;
  // What the whole budget's status is decided on (wholeStatus), held
  // against the month's spending as it stands on the day shown.
  final limits = hasBudget
      ? book.budgetService.wholeBudget(today.year, today.month)
      : null;
  final days = monthEnd(today.year, m).day;
  const noBudget = '沒有設定每月總預算';

  // What the widget shows on [day], the month having spent [spent] by
  // then: the one place each figure is worked out, for the day written
  // and every day ahead alike.
  Map<String, Object?> face(BusinessDate day, int spent) {
    // Decided by the budget rules, worded by the status presentation: the
    // widget shows these words and colours by `state`.
    final status = limits == null
        ? null
        : budgetStatus(
            spent: spent,
            limit: limits.allowed,
            warningPercent: limits.warning,
          );
    final over = status is BudgetOver;
    final state = status == null ? '' : budgetLook(status).id;
    final used = hasBudget ? percent(spent, allowance) : null;
    final pace = hasBudget ? percent(day.day, days) : null;
    // The same days as 總覽's week, from Sunday, each as it counts on
    // [day]: a 預定 entry once its day has come.
    final first = startOfWeek(day).asUtcMidnight;
    final daySpent = [
      for (var i = 0; i < 7; i++)
        book.reportService.spentOn(
          first.add(Duration(days: i)),
          asOf: day.asUtcMidnight,
        ),
    ];
    final weekday = weekdayIndex(day);
    final week = _weekHeights(daySpent, weekday);
    if (figures != WidgetFigures.amounts) {
      // No amount at all: the share used, and the week only as heights.
      return {
        'figure': used == null ? '—' : '已用 $used%',
        'detail': used == null
            ? noBudget
            : over
            ? StatusWords.over
            : '',
        'state': state,
        'progress': used?.clamp(0, 100),
        'pace': pace,
        'week': week,
        'weekTotal': '',
        'today': weekday,
        'shortLabel': '$m 月預算',
        'shortFigure': used == null ? '—' : '已用 $used%',
      };
    }
    return {
      'figure': groupDigits(spent),
      'detail': status == null
          ? noBudget
          : '${budgetLead(status)} ${groupDigits(budgetFigure(status))}',
      'state': state,
      'progress': used?.clamp(0, 100),
      'pace': pace,
      'week': week,
      'weekTotal': groupDigits(daySpent.fold(0, (a, b) => a + b)),
      'today': weekday,
      'shortLabel': status == null
          ? '$m 月支出'
          : over
          ? '$m 月${StatusWords.over}'
          : '$m 月預算剩',
      'shortFigure': status == null
          ? groupDigits(spent)
          : groupDigits(budgetFigure(status)),
    };
  }

  // Each later day of the month, by its date: the month has spent by then
  // what it has today, and each day since as it counts once come.
  var spent = book.reportService.expense(today.year, m);
  final shown = face(written, spent);
  final ahead = <String, Object?>{};
  final start = written.asUtcMidnight;
  for (var n = 1; written.day + n <= days; n++) {
    final at = start.add(Duration(days: n));
    spent += book.reportService.spentOn(at, asOf: at);
    ahead[BusinessDate.of(at).toString()] = face(BusinessDate.of(at), spent);
  }
  final amounts = figures == WidgetFigures.amounts;
  return {
    'v': 2,
    'month': YearMonth(today.year, m).toString(),
    'date': written.toString(),
    'title': amounts ? '$m 月支出' : '$m 月預算',
    'budget': amounts && hasBudget ? '預算 ${groupDigits(allowance)}' : '',
    ...shown,
    'ahead': ahead,
    'stale': widgetStaleFace,
  };
}

/// The budget for all spending, or null when no total budget is set.
Budget? _wholeBudget(List<Budget> budgets) {
  Budget? total;
  for (final b in budgets) {
    if (b.category == allSpending && b.limit > 0) total = b;
  }
  return total;
}

/// Each day of [daySpent] as a share of the week's largest day, -1 for
/// the days after [weekday].
List<int> _weekHeights(List<int> daySpent, int weekday) {
  final most = daySpent.fold(0, (a, b) => max(a, b));
  return [
    for (var i = 0; i < 7; i++)
      i > weekday
          ? -1
          : most <= 0
          ? 0
          : percent(max(daySpent[i], 0), most),
  ];
}

/// Every text [snapshot] keeps, but for its dates, may name a month or a
/// share used (已用 62%) and nothing else with a digit in it: no amount
/// spent, left or for the week, however short.
void expectNoAmount(Object? snapshot) {
  void walk(Object? value, String at) {
    switch (value) {
      case Map<String, Object?>():
        for (final MapEntry(:key, :value) in value.entries) {
          if (key == 'month' || key == 'date') continue;
          walk(value, '$at.$key');
        }
      case List<Object?>():
        for (final (i, item) in value.indexed) {
          walk(item, '$at[$i]');
        }
      case String():
        final rest = value.replaceAll(RegExp(r'已用 \d{1,3}%|\d{1,2} 月'), '');
        expect(rest, isNot(contains(RegExp(r'\d'))), reason: '$at: $value');
    }
  }

  expect(snapshot, isNotNull);
  walk(snapshot, 'snapshot');
}
