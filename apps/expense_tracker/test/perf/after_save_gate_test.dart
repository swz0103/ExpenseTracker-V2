@Tags(['timing'])
library;

import 'dart:io';
import 'dart:math';

import 'package:expense_tracker/src/app/ledger_investments.dart' show returnsOf;
import 'package:expense_tracker/src/app/ledger_reports.dart';
import 'package:expense_tracker/src/app/review_list.dart';
import 'package:ledger_reports/testing.dart' show sumsBetween;
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/repositories/holding_repository.dart'
    show readHoldings;
import 'package:expense_tracker/src/features/reminders/model/reminder_settings.dart';
import 'package:expense_tracker/src/features/reminders/model/budget_notices.dart';
import 'package:expense_tracker/src/features/reminders/model/reminder_alerts.dart';
import 'package:expense_tracker/src/features/reminders/ui/reminders_section.dart'
    show reminderBookOf;
import 'package:flutter_test/flutter_test.dart';

import '../support/held.dart';
import '../support/timing_gate.dart';
import '../support/trade_book.dart';

/// What a save costs the screens that read right after it, and what a
/// trade's own save costs (review 93, R93-5): the save gate times the
/// write and its indexes only, so the reads after it and the trades went
/// unwatched.
///
/// On the book of [tradeBook], every entry on one account, each the
/// least of [_tries] within a run, as a ratio so it holds on any machine:
///
/// - `balance`, `netWorth`: the first read of the account's balance, and
///   of net worth, after an ordinary save (R93-1: the account's running
///   balance was built again from every entry), at 100,000 entries
///   against 3,600;
/// - `trade`: a sale saved, edited and deleted at 100,000 (R93-2: each
///   replayed every stock's trades, twice), against one replay of the
///   whole book's holdings: what a trade's save costs is its stock's
///   trades, the same 3,000 in both books, so a ratio of the two books
///   would not see it;
/// - `usual`: 記一筆's `usual()` after a save (R93-12), which reads the
///   last 90 days, at 100,000 against 3,600;
/// - `rate`: 投資與股息's yearly rate of everything after a save (review
///   101, R101-6: it read every entry of the book for a handful of
///   trades), at 100,000 against 3,600, on books of 60 trades
///   (`tradeBook(lots: 2)`) so the trades do not hide the rest: what it
///   reads is each stock's trades, the same in both books;
/// - `compare`: 報表 › 比較 after a save (WP-f, R93-3), this year to
///   today against the same days last year, at 100,000, as a share of
///   summing both spans from their entries, which is what it did before:
///   now it adds up the month tallies kept and works out again only the
///   month the save touched.
/// - `recurring`: 總覽's 即將扣款 and 定期交易's `due` and `upcoming`
///   after an ordinary save (review 111, R111-1: every save grouped the
///   bookings of every item from the whole book again), at 100,000
///   against 3,600, on books of eight monthly items booked for three
///   years;
/// - `dayTurn`: the ledger's day turned (`checkDay`) with a buy an old
///   book dated into the new day, and the first trade saved on it, at
///   100,000 entries with 60 trades, against one replay of the whole
///   book's holdings (R111-2: the turn replayed every holding from every
///   entry, and that trade's save replayed them all again): what it
///   costs is the stocks with trades dated into the new day, and the
///   stock traded;
/// - `plan`: what a change costs the notifications and the calendar,
///   which follow the book on any tab (review 113, R113-4): `planFor`,
///   the budgets past their mark `noteBudgets` asks for and the calendar's
///   `dueReminders()` after an ordinary save, every reminder asked for,
///   at 100,000 against 3,600, on the books of `recurring` with five
///   budgets;
/// - `review`: 更多's red count of 待檢查紀錄 (`ReviewList.count`: the
///   records to put right not marked 看過了, D161) after an ordinary save
///   (review 112, R112-4: every change mapped every entry of the book
///   through `BookMapping` again), at 100,000 against 3,600; 看過了 is
///   read off the book step's few fixes, never off the entries.
/// - `flagged`: the same count after an ordinary save on a book of
///   100,000 with 10,000 records listed (`tradeBook(foreign: 10000)`:
///   US\$ spending with no worth at home, as an old foreign book keeps
///   thousands), against `review` at 3,600 (review 116, R116-1: every
///   save built and sorted the whole list of records listed again, 5 ms
///   with 10,000): the list is kept until a record listed comes or goes.
///
/// Each ratio is the median of the runs the contention witness did not
/// mark (held.dart, `mediansOf`); too few clean runs is INCONCLUSIVE, a
/// failure under `CI`. With `BENCH=1` the times are printed.
void main() {
  final bench = Platform.environment['BENCH'] != null;
  final today = tradeBookToday;

  test('the reads after a save, and a trade saved, do not grow with the '
      'book', () async {
    final large = tradeBook(recurring: _items, budgets: _budgets);
    final small = tradeBook(size: _small, recurring: _items, budgets: _budgets);
    final preferences = ReminderSettings()
      ..update(dueAlerts: true, dailyNudge: true, budgetAlerts: true);
    final noon = DateTime(today.year, today.month, today.day, 12);
    expect(large.entries.length, 100000);
    expect(small.entries.length, _small);
    var n = 0;
    Entry spend() => Entry(
      id: 'x${n++}',
      date: today,
      type: EntryType.expense,
      amount: 100,
      account: 'bank',
      category: '飲食',
    );
    final r = Random(3);
    Entry sale() => Entry(
      id: 'x${n++}',
      date: today,
      type: EntryType.sell,
      amount: 1000,
      account: 'bank',
      holding: '${1101 + r.nextInt(20)}',
      shares: 1 + r.nextInt(50),
    );

    /// One try of each on [ledger], in µs: the first read of a balance
    /// and of net worth after a save, a sale saved, edited and deleted,
    /// and `usual()` after a save.
    Map<String, int> once(Ledger ledger) {
      final watch = Stopwatch();
      int timed(void Function() run) {
        watch
          ..reset()
          ..start();
        run();
        return watch.elapsedMicroseconds;
      }

      final commands = ledger.entryCommands;
      final balances = ledger.balanceService;
      commands.add(spend());
      final balance = timed(() => balances.balance('bank'));
      commands.add(spend());
      final worth = timed(() => balances.netWorth(today));
      final s = sale();
      final edited = Entry(
        id: s.id,
        date: today,
        type: EntryType.sell,
        amount: 900,
        account: 'bank',
        holding: s.holding,
        shares: s.shares + 1,
      );
      final trade = timed(() {
        commands.add(s);
        commands.replace(edited);
        expect(commands.remove(s.id), isNotNull);
      });
      commands.add(spend());
      final usual = timed(() => ledger.entryQueryService.usual());
      // 比較 after a save: this year against last (WP-f, R93-3), and the
      // same two spans summed from their entries, as a measure.
      commands.add(spend());
      final year = DateTime.utc(today.year);
      final lastYear = DateTime.utc(today.year - 1);
      final dayBefore = DateTime.utc(today.year - 1, today.month, today.day);
      final reports = LedgerReports(ledger);
      final compare = timed(() {
        sumsBetween(reports, year, today);
        sumsBetween(reports, lastYear, dayBefore);
      });
      final raw = timed(() {
        _rawSums(ledger, year, today);
        _rawSums(ledger, lastYear, dayBefore);
      });
      commands.add(spend());
      final recurring = timed(() {
        final service = ledger.recurringService;
        expect(service.due.length + service.upcoming.length, _items);
      });
      // What the notifier (`sync`: `noteBudgets`, then `planFor`) and
      // the calendar (`sync`) work out after a save, as they follow it.
      commands.add(spend());
      final plan = timed(() {
        final book = reminderBookOf(ledger);
        final made = planFor(book, preferences, noon);
        budgetCrossings(reminderBookOf(ledger), preferences);
        reminderBookOf(ledger).dueReminders();
        expect(made.alerts, isNotEmpty);
      });

      commands.add(spend());
      final review = timed(() => ReviewList.of(ledger).count);

      final whole = timed(
        () => readHoldings(const [], ledger.entries.all, today),
      );
      return {
        'whole': whole,
        'balance': balance,
        'netWorth': worth,
        'trade': trade,
        'usual': usual,
        'compare': compare,
        'raw': raw,
        'recurring': recurring,
        'review': review,
        'plan': plan,
      };
    }

    // The day turned on a book of few trades, which a turn replaying
    // every holding reads whole.
    var day = today;
    final turning = tradeBook(lots: 2, ahead: 200, clock: () => day);

    /// The least of [_tries] of a day's turn and the first trade saved on
    /// the new day (an ordinary save before them), and of one whole
    /// replay, in µs.
    ({int turn, int whole}) leastTurn() {
      var turn = 1 << 62;
      var whole = 1 << 62;
      for (var i = 0; i < _tries; i++) {
        final next = day.add(const Duration(days: 1));
        turning.entryCommands.add(spend());
        day = next;
        final watch = Stopwatch()..start();
        turning.checkDay();
        turning.entryCommands.add(
          Entry(
            id: 'x${n++}',
            date: day,
            type: EntryType.buy,
            amount: 1000,
            account: 'bank',
            holding: '${1101 + r.nextInt(20)}',
            shares: 10,
          ),
        );
        turn = min(turn, watch.elapsedMicroseconds);
        watch
          ..reset()
          ..start();
        readHoldings(const [], turning.entries.all, day);
        whole = min(whole, watch.elapsedMicroseconds);
      }
      return (turn: turn, whole: whole);
    }

    /// The least of [_tries] of the rate of everything right after a
    /// save on [ledger], in µs.
    int leastRate(Ledger ledger) {
      var best = 1 << 62;
      for (var i = 0; i < _tries; i++) {
        ledger.entryCommands.add(spend());
        final watch = Stopwatch()..start();
        returnsOf(ledger).rate();
        best = min(best, watch.elapsedMicroseconds);
      }
      return best;
    }

    // 10,000 records listed, of which a save of another changes none.
    final flaggedLarge = tradeBook(foreign: _flaggedRecords);

    /// The least of [_tries] of 更多's count right after a save on
    /// [flaggedLarge], in µs.
    int leastFlagged() {
      var best = 1 << 62;
      for (var i = 0; i < _tries; i++) {
        flaggedLarge.entryCommands.add(spend());
        final watch = Stopwatch()..start();
        ReviewList.of(flaggedLarge).count;
        best = min(best, watch.elapsedMicroseconds);
      }
      return best;
    }

    Map<String, int> least(Ledger ledger) {
      final best = <String, int>{};
      for (var i = 0; i < _tries; i++) {
        for (final MapEntry(:key, :value) in once(ledger).entries) {
          best[key] = min(best[key] ?? value, value);
        }
      }
      return best;
    }

    // What the first save after opening works out once (the entries'
    // indexes, the stocks answered) is not what is gated.
    final fewLarge = tradeBook(lots: 2);
    final fewSmall = tradeBook(size: _small, lots: 2);
    for (final ledger in [large, small]) {
      ledger.balanceService.netWorth(today);
      ledger.entryQueryService.usual();
      once(ledger);
    }
    for (final ledger in [fewLarge, fewSmall]) {
      returnsOf(ledger).rate();
      leastRate(ledger);
    }
    leastTurn();
    expect(ReviewList.of(flaggedLarge).count, _flaggedRecords);
    leastFlagged();
    // Over a limit: a save rebuilt the account's running balance, a
    // trade replayed every stock, `usual()` grew with the book, the
    // rate read every entry, 比較 summed every entry of its spans, the
    // recurring items' bookings were grouped from the whole book, the
    // day's turn replayed every holding, what falls due grew with the
    // book, 更多's count mapped every entry again, or built the list of
    // records listed again for a save of another.
    await timingGate(
      'after a save, 100k against 3.6k',
      () => mediansOf(
        run: () async {
          final held = await timeHeld(() async {
            final big = least(large);
            final few = least(small);
            final turned = leastTurn();
            final flagged = leastFlagged();
            if (bench) {
              // ignore: avoid_print
              print('review, 10k listed: 100k $flagged (µs)');
              // ignore: avoid_print
              print(
                'day turn: ${turned.turn}, whole replay ${turned.whole} (µs)',
              );
              // ignore: avoid_print
              print('100k $big; 3.6k $few (µs)');
              // ignore: avoid_print
              print(
                'rate: 100k ${leastRate(fewLarge)}, '
                '3.6k ${leastRate(fewSmall)} (µs)',
              );
            }
            return {
              for (final key in [
                'balance',
                'netWorth',
                'usual',
                'recurring',
                'review',
                'plan',
              ])
                key: big[key]! / max(1, few[key]!),
              'trade': big['trade']! / max(1, big['whole']!),
              'compare': big['compare']! / max(1, big['raw']!),
              'rate': leastRate(fewLarge) / max(1, leastRate(fewSmall)),
              'dayTurn': turned.turn / max(1, turned.whole),
              'flagged': flagged / max(1, few['review']!),
            };
          });
          return Held(held.result, held.heldUs, held.load);
        },
        limits: const {
          'balance': _balanceMost,
          'netWorth': _worthMost,
          'trade': _tradeMost,
          'usual': _usualMost,
          'compare': _compareMost,
          'rate': _rateMost,
          'recurring': _recurringMost,
          'dayTurn': _dayTurnMost,
          'review': _reviewMost,
          'flagged': _flaggedMost,
          'plan': _planMost,
        },
      ),
    );
  }, timeout: const Timeout(Duration(minutes: 10)));
}

/// The smaller book's size, as the save gate's.
const _small = 3600;

/// How many tries of each a run takes the least of.
const _tries = 7;

/// The largest ratio a first balance read after a save may take, 100k
/// against 3.6k: about twice the largest measured (thresholds.md; it
/// was 50–85 when every save built the account's balance again).
const _balanceMost = 3.0;

/// The largest ratio a first net-worth read after a save may take: about
/// twice the largest measured (55–81 before).
const _worthMost = 5.0;

/// The largest share of one whole replay of the holdings a sale saved,
/// edited and deleted may take: about twice the largest measured (4.6–7.3
/// before, when each replayed every stock twice).
const _tradeMost = 0.6;

/// The largest ratio `usual()` after a save may take: about twice the
/// largest measured. It reads the last 90 days, so it grows with how many
/// entries they hold (R93-12); the limit keeps it from growing further.
const _usualMost = 45.0;

/// The largest ratio the rate of everything after a save may take, 100k
/// against 3.6k: about twice the largest measured (thresholds.md; it read
/// every entry before, R101-6).
const _rateMost = 3.0;

/// The largest share of summing the two spans from their entries that
/// 比較 after a save may take, at 100k (WP-f, R93-3): about twice the
/// largest measured (thresholds.md; it was 1.9–2.1 when 比較 summed
/// both spans' entries on every build).
const _compareMost = 0.05;

/// What [from] to [to] came to, summed from every entry of those days
/// that counts: what 比較 summed on every build before WP-f.
(int, int, Map<String, int>) _rawSums(
  Ledger ledger,
  DateTime from,
  DateTime to,
) {
  var income = 0;
  var expense = 0;
  final byCategory = <String, int>{};
  for (
    var m = DateTime.utc(from.year, from.month);
    !m.isAfter(to);
    m = DateTime.utc(m.year, m.month + 1)
  ) {
    for (final e in countedOn(
      ledger.entries.inMonth(m.year, m.month),
      ledger.today,
    )) {
      if (e.date.isBefore(from) || e.date.isAfter(to)) continue;
      income += e.earning;
      expense += e.spending;
      for (final (name, value) in e.spendingParts) {
        byCategory[name] = (byCategory[name] ?? 0) + value;
      }
    }
  }
  return (income, expense, byCategory);
}

/// How many monthly recurring items the books for `recurring` hold.
const _items = 8;

/// The largest ratio `due` and `upcoming` after a save may take, 100k
/// against 3.6k: about twice the largest measured (thresholds.md; ×15–27
/// when the bookings were grouped from every entry, R111-1).
const _recurringMost = 5.0;

/// The largest share of one whole replay of the holdings a day's turn
/// and the first trade saved on it may take: about twice the largest
/// measured (1.7–3.1 when both replayed every holding, R111-2).
const _dayTurnMost = 0.1;

/// The budgets of the books for `plan`: a category's, all spending's,
/// a tag's, one past its limit and one carried over.
const _budgets = [
  Budget('飲食', 50000),
  Budget(allSpending, 100000),
  Budget('居家', 500, carry: true),
  Budget('#旅行', 3000),
  Budget('交通', 2000, warning: 70),
];

/// The largest ratio what the notifications and the calendar work out
/// after a save may take, 100k against 3.6k: about twice the largest
/// measured (thresholds.md, review 113; ×1.8–2.1 before, when it was
/// worked out three times a change, ×1.4–3.1 after). Its sharing is held
/// by `shared_plan_property_test.dart`, which a ratio cannot see.
const _planMost = 6.0;

/// The largest ratio 更多's count after a save may take, 100k against
/// 3.6k: about four times the largest measured (thresholds.md; ×31–61 when
/// every change mapped the whole book, R112-4).
const _reviewMost = 5.0;

/// How many records 待檢查紀錄 lists on the book of `flagged`.
const _flaggedRecords = 10000;

/// The largest ratio 更多's count after a save may take with 10,000
/// records listed at 100,000, against `review` at 3,600 (review 116,
/// R116-1: before, ×1,000 and more): the WP-ae limit, thresholds.md.
const _flaggedMost = 5.0;
