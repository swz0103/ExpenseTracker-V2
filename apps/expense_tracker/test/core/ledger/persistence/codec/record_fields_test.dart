import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:domain/credit_cards.dart' show CardScheduleChange;
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/book_settings_json.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/category_refs.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/record_fields.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/capture_json.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/goal_json.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/record_json.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/recurring_json.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/captures.dart';
import '../../../../support/records_doc.dart';

/// The fields the data source keeps of a record it was read with but does
/// not know: every field this version writes must be known, or a record
/// changed here would carry its old value of it along.
void main() {
  final day = DateTime.utc(2026, 10, 4);
  final entry = Entry(
    id: 'e',
    date: day,
    type: EntryType.expense,
    amount: 100,
    account: 'a',
    category: '飲食',
    note: 'n',
    to: 'b',
    holding: '2330',
    shares: 1,
    recurring: 'r',
    merchant: 'm',
    tags: const ['t'],
    parts: const [('飲食', 60), ('交通', 40)],
    fee: 1,
    tax: 1,
    refundOf: 'x',
    installments: 3,
    average: true,
    split: true,
    home: 1,
    received: 1,
    group: 'g',
    dayTrade: true,
    mark: EntryMark.reward,
    settles: const ['s'],
    feeAs: '飲食',
    loanPeriod: 3,
  );
  final bought = Entry(
    id: 'p',
    date: day,
    type: EntryType.buy,
    amount: 289,
    account: 'a',
    holding: '2330',
    shares: 3,
    price: 96.35,
  );
  final refs = CategoryRefs([
    Category('飲食', 'food', 1, id: 'c1'),
    Category('交通', 'travel', 1, id: 'c2'),
  ]);

  /// The fields written of each collection, over every record of it.
  final written = <String, Set<String>>{};
  final doc = RecordsDoc.read();

  void allKnown(String collection, Map<String, Object?> json) {
    expect(unknownFields(collection, json), isNull, reason: '$json');
    // And docs/architecture/records.md has each, of the type written.
    expect(doc.problems(collection, json), isEmpty);
    (written[collection] ??= {}).addAll(json.keys);
  }

  test('every field written of each kind of record is known', () {
    allKnown(
      'account',
      accountToJson(
        Account(
          'a',
          '卡',
          AccountKind.card,
          1,
          currency: 'USD',
          icon: 'i',
          closingDay: 5,
          dueDay: 20,
          limit: 1,
          archived: true,
          inNetWorth: false,
          principal: 1,
          place: 1,
          color: 1,
          closes: {day: day},
          brokerDiscount: 2800,
          lastFour: '0012',
          moreFours: ['5678'],
          unbilledOpening: (owed: 1, on: day),
          history: [
            CardScheduleChange(
              until: BusinessDate(2026, 11, 5),
              closingDay: 25,
              dueDay: 10,
            ),
          ],
        ),
        LoanTerms(
          rate: 1,
          months: 1,
          repay: LoanRepay.even,
          payFrom: 'b',
          start: day,
          changedOn: day,
          anchor: (periods: 3, asOf: day),
          prepay: (kind: LoanPrepay.shorten, on: day, keep: 5000),
        ),
      ),
    );
    final child = Category(
      '早餐',
      'food',
      1,
      income: true,
      parent: '飲食',
      archived: true,
      place: 1,
      outsideBudget: true,
      standsFor: const ['股息收入'],
    );
    allKnown('category', categoryToJson(child));
    allKnown('category', categoryToJson(child, refs));
    allKnown('entry', entryToJson(entry));
    allKnown('entry', entryToJson(entry, refs));
    allKnown('entry', entryToJson(bought));
    final budget = Budget(
      '飲食',
      1,
      warning: 50,
      carry: true,
      carryTurns: [day],
      since: day,
      earlier: [BudgetStep(day, 2)],
      investing: true,
    );
    allKnown('budget', budgetToJson(budget));
    allKnown('budget', budgetToJson(budget, refs));
    final recurring = Recurring(
      id: 'r',
      name: 'n',
      amount: 1,
      day: 1,
      account: 'a',
      category: '飲食',
      active: false,
      unit: RepeatUnit.week,
      every: 2,
      start: day,
      end: day,
      income: true,
      merchant: 'm',
      auto: true,
      skipped: {day},
      byHand: {day},
      openFrom: day,
      firstDue: day,
      movedBack: day,
      earlierDays: {day},
      scheduledFrom: day,
    );
    allKnown('recurring', recurringToJson(recurring));
    allKnown('recurring', recurringToJson(recurring, refs));
    allKnown(
      'goal',
      goalToJson(
        Goal(
          id: 'g',
          name: 'n',
          icon: 'i',
          color: 1,
          target: 1,
          since: day,
          due: day,
          opening: 1,
          puts: [GoalPut(day, 1)],
          closedOn: day,
        ),
      ),
    );
    allKnown(
      'capture',
      captureToJson(
        Capture(
          id: 'c',
          amount: 1,
          at: day,
          merchant: 'm',
          lastFour: '1234',
          kind: 'k',
          invoice: 'i',
          text: 't',
          unverified: true,
          sources: const [CaptureSource('c', 'bank')],
          state: CaptureState.booked,
        ),
      ),
    );
    allKnown('capture', captureToJson(tradedOf('t')));
    final trashed = Trashed(entry, day, order: 1, letGo: day, spentOn: day);
    allKnown('trash', trashedToJson(trashed));
    allKnown('trash', trashedToJson(trashed, refs));
    allKnown(
      'setting',
      brokerSettingsToJson(const BrokerSettings(discount: 2800)),
    );
    // Each record above sets every field its kind has, so the fields
    // written are all the fields read: a field written that is not read
    // would be kept as one a later version wrote and merged back over
    // every rewrite of the row.
    expect(written, {
      for (final MapEntry(:key, :value) in recordFields.entries) key: value,
    });
  });

  test('an older app keeps the day a loan\'s terms '
      'changed when it writes the account again', () {
    final json = accountToJson(
      Account('car', '車貸', AccountKind.loan, -120000),
      LoanTerms(rate: 200, changedOn: day),
    );
    expect(unknownFields('account', json), isNull);
    // What such an app reads, by the fields it knew: it passes over the
    // day and keeps it as a later version's, to write back as it was.
    final older = {...recordFields['account']!}..remove('loanChangedOn');
    expect(
      {
        for (final key in json.keys)
          if (!older.contains(key)) key: json[key],
      },
      {'loanChangedOn': '2026-10-04'},
    );
    // Written back with it, this version reads the day again.
    expect(loanTermsFromJson(json)?.changedOn, day);
  });

  test('an older app keeps a loan\'s count, its prepayment '
      'choice and a repayment\'s period as a later version\'s, and '
      'changing the terms there leaves the choice unknown here', () {
    final terms = LoanTerms(
      rate: 200,
      months: 120,
      changedOn: day,
      anchor: (periods: 7, asOf: day),
      prepay: (kind: LoanPrepay.lower, on: day, keep: null),
    );
    final json = accountToJson(
      Account('car', '車貸', AccountKind.loan, -120000),
      terms,
    );
    final older = {...recordFields['account']!}
      ..removeAll(['loanAnchor', 'loanPrepay', 'loanTermsSeal']);
    final kept = {
      for (final key in json.keys)
        if (!older.contains(key)) key: json[key],
    };
    expect(kept, {
      'loanAnchor': {'periods': 7, 'asOf': '2026-10-04'},
      'loanPrepay': {'kind': 'lower', 'on': '2026-10-04'},
      'loanTermsSeal': '200/120/',
    });
    // Written back unchanged: all read again.
    final back = loanTermsFromJson(json)!;
    expect(
      (back.anchor, back.prepay, back.changedOn),
      (terms.anchor, terms.prepay, day),
    );
    // The older app changed the rate and wrote the rest back as it was:
    // the count holds, the choice is unknown.
    final changed = loanTermsFromJson({...json, 'rate': 250})!;
    expect(
      (changed.anchor, changed.prepay, changed.changedOn),
      (terms.anchor, null, day),
    );
    // An app that knows the change day but not the seal
    // changed the rate on 10/20; the day it wrote is kept.
    final later = DateTime.utc(2026, 10, 20);
    expect(
      loanTermsFromJson({...json, 'rate': 250, 'loanChangedOn': '2026-10-20'})!
          .changedOn,
      later,
    );
    // No seal without a choice to seal.
    expect(
      accountToJson(
        Account('car', '車貸', AccountKind.loan, -120000),
        LoanTerms(rate: 200, changedOn: day),
      ).containsKey('loanTermsSeal'),
      isFalse,
    );
    // An older book: no count, no choice, nothing to step up.
    final before = {...json}
      ..remove('loanAnchor')
      ..remove('loanPrepay')
      ..remove('loanTermsSeal');
    expect(
      (loanTermsFromJson(before)!.anchor, loanTermsFromJson(before)!.prepay),
      (null, null),
    );
    // A way of prepaying a later version knows reads as none, and is
    // kept as that version wrote it.
    final later82 = {
      ...json,
      'loanPrepay': {'kind': 'later', 'on': '2026-10-04', 'keep': 5},
    };
    expect(loanTermsFromJson(later82)!.prepay, isNull);
    // With the seal it was kept for.
    expect(unknownFields('account', later82), {
      'loanPrepay': {'kind': 'later', 'on': '2026-10-04', 'keep': 5},
      'loanTermsSeal': '200/120/',
    });
    expect(unknownFields('account', json), isNull);
    // A payment kept of nothing, or a shortened term without one, is
    // damaged: no choice.
    for (final prepay in [
      {'kind': 'shorten', 'on': '2026-10-04', 'keep': 0},
      {'kind': 'shorten', 'on': '2026-10-04', 'keep': -10},
      {'kind': 'lower', 'on': '2026-10-04', 'keep': -1},
      {'kind': 'shorten', 'on': '2026-10-04'},
    ]) {
      expect(
        loanTermsFromJson({...json, 'loanPrepay': prepay})!.prepay,
        isNull,
        reason: '$prepay',
      );
    }
    expect(
      loanTermsFromJson({
        ...json,
        'loanPrepay': {'kind': 'shorten', 'on': '2026-10-04', 'keep': 10},
      })!.prepay,
      (kind: LoanPrepay.shorten, on: day, keep: 10),
    );
    expect(
      () => loanTermsFromJson({...json, 'loanAnchor': 'x'}),
      throwsFormatException,
    );
    // A repayment's period: kept by an older app, read back here.
    final paid = entryToJson(
      Entry(
        id: 'r',
        date: day,
        type: EntryType.transfer,
        amount: 8812,
        account: 'bank',
        to: 'car',
        loanPeriod: 8,
      ),
    );
    final olderEntry = {...recordFields['entry']!}..remove('loanPeriod');
    expect(
      {
        for (final key in paid.keys)
          if (!olderEntry.contains(key)) key: paid[key],
      },
      {'loanPeriod': 8},
    );
    expect(entryFromJson(paid).loanPeriod, 8);
    expect(entryFromJson({...paid}..remove('loanPeriod')).loanPeriod, isNull);
    expect(entryFromJson({...paid, 'loanPeriod': 0}).loanPeriod, isNull);
  });

  test('only what this version does not read is kept', () {
    expect(
      unknownFields('entry', {
        'id': 'e',
        'amount': 1,
        '_v': 2,
        '_at': 3,
        'mood': 'happy',
        'weather': {'sun': true},
      }),
      {
        'mood': 'happy',
        'weather': {'sun': true},
      },
    );
    expect(unknownFields('market', {'odd': 1}), isNull);
  });

  test('a mark a later version knows reads as none and is kept as '
      'written; one this version knows is read', () {
    final json = entryToJson(
      Entry(
        id: 'e',
        date: DateTime.utc(2026, 10, 3),
        type: EntryType.expense,
        amount: 80,
        account: 'cash',
        mark: EntryMark.readAsSpending,
      ),
    );
    expect(unknownFields('entry', json), isNull);
    expect(entryFromJson(json).mark, EntryMark.readAsSpending);
    final later = {...json, 'mark': 'later'};
    expect(entryFromJson(later).mark, isNull);
    expect(unknownFields('entry', later), {'mark': 'later'});
    expect(unknownFields('entry', {...json}..remove('mark')), isNull);
  });
}
