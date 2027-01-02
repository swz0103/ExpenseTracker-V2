import 'package:expense_tracker/src/app/capture_intake.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/captures/model/capture_settings.dart';
import 'package:flutter_test/flutter_test.dart';

import '../baseline/baseline_ledger.dart';
import '../support/captures.dart';

/// 刷卡自動入帳: what is heard of goes into the book, and, turned on, the
/// sure ones are booked at once.
void main() {
  late Ledger ledger;
  late CaptureIntake intake;

  setUp(() {
    ledger = Ledger(
      today: day(2026, 12, 21),
      accounts: const [
        Account('cube', '日常卡', AccountKind.card, 0, lastFour: '1234'),
      ],
      categories: starterCategories(),
      entries: [
        Entry(
          id: 'before',
          date: day(2026, 12, 1),
          type: EntryType.expense,
          amount: 60,
          account: 'cube',
          category: starterFood,
          merchant: '早餐店',
        ),
      ],
      holdings: const [],
      budgets: const [],
      recurring: const [],
    );
    intake = CaptureIntake(CaptureSettings());
  });

  List<String> waiting() => [for (final c in ledger.captures.waiting) c.id];

  test('off, as it is at first, all wait for the person', () {
    expect(intake.on, isFalse);
    expect(intake.take(ledger, [captureOf('a')]), isNull);
    expect(waiting(), ['a']);
  });

  test('on, a purchase its notice and its mail name by two numbers of one '
      'card is booked once', () {
    intake.turn(on: true);
    ledger.accountCommands.updateAccount(
      ledger.account('cube').withFours(['1234', '5678']),
    );
    expect(intake.take(ledger, [captureOf('a', lastFour: '5678')])!.count, 1);
    expect(intake.take(ledger, [captureOf('m', from: 'mail')]), isNull);
    expect(waiting(), isEmpty);
    expect({for (final e in ledger.entries.all) e.id}, {'capture-a', 'before'});
  });

  test('on, the sure ones are booked at once and taken back by the undo; '
      'the rest wait', () {
    intake.turn(on: true);
    final booked = intake.take(ledger, [
      captureOf('a'),
      captureOf('b', merchant: '書店', amount: 320),
    ])!;
    expect(booked.count, 1);
    final entry = ledger.entries.byId('capture-a')!;
    expect(
      (entry.amount, entry.account, entry.category, entry.merchant),
      (75, 'cube', starterFood, '早餐店'),
    );
    expect(waiting(), ['b']);
    booked.undo();
    expect(ledger.entries.byId('capture-a'), isNull);
    expect(waiting(), unorderedEquals(['a', 'b']));
  });

  test('on, a trade in shares still waits, its account and stock known', () {
    intake.turn(on: true);
    expect(intake.take(ledger, [tradedOf('m.0'), captureOf('a')])!.count, 1);
    expect(waiting(), ['m.0']);
    expect([
      for (final e in ledger.entries.all) e.id,
    ], isNot(contains('capture-m.0')));
    expect(ledger.holding('9901'), isNull);
  });

  test('turned on, what waits already stays; heard of again, it is not '
      'booked, nor one booked before', () {
    intake
      ..take(ledger, [captureOf('a')])
      ..turn(on: true);
    expect(intake.take(ledger, [captureOf('a')]), isNull);
    expect(waiting(), ['a']);
    final next = captureOf('b', at: DateTime.utc(2026, 12, 21, 8));
    expect(intake.take(ledger, [next])?.count, 1);
    expect(intake.take(ledger, [next]), isNull);
    expect(ledger.entries.byId('capture-b'), isNotNull);
  });

  test('nothing sure among them tells nothing', () {
    intake.turn(on: true);
    expect(intake.take(ledger, [captureOf('a', merchant: '書店')]), isNull);
    expect(intake.take(ledger, const []), isNull);
    expect(waiting(), ['a']);
  });

  test('an e-invoice the book has by its number is not kept again', () {
    ledger.entryCommands.add(
      Entry(
        id: 'scanned',
        date: day(2026, 12, 5),
        type: EntryType.expense,
        amount: 65,
        account: 'cube',
        category: starterFood,
        note: '拿鐵 發票 AB00000001',
        mark: EntryMark.invoice,
      ),
    );
    final at = day(2026, 12, 5);
    intake.take(ledger, [
      invoiced('a', at, number: 'AB00000001'),
      invoiced('b', at, number: 'AB00000002'),
    ]);
    expect(waiting(), ['b']);
    // Nor one another mail told of, left out since.
    ledger.captureCommands.ignore(['b']);
    intake.take(ledger, [invoiced('c', at, number: 'AB00000002')]);
    expect(waiting(), isEmpty);
    intake
      ..turn(on: true)
      ..take(ledger, [invoiced('d', at, number: 'AB00000004')]);
    expect(waiting(), ['d']);
  });

  test("an e-invoice in a mail that may not be the ministry's does not stand "
      'for one that is', () {
    final at = day(2026, 12, 5);
    intake
      ..take(ledger, [invoiced('a', at, unverified: true)])
      ..take(ledger, [invoiced('b', at, unverified: true)]);
    expect(waiting(), ['a']);
    intake.take(ledger, [invoiced('c', at)]);
    expect(waiting(), unorderedEquals(['a', 'c']));
    intake.take(ledger, [invoiced('d', at, unverified: true)]);
    expect(waiting(), unorderedEquals(['a', 'c']));
  });

  test('those following it are told when it is turned on or off', () {
    var told = 0;
    void heard() => told++;
    intake
      ..addListener(heard)
      ..turn(on: true)
      ..turn(on: true)
      ..turn(on: false)
      ..removeListener(heard)
      ..turn(on: true);
    expect(told, 2);
  });
}
