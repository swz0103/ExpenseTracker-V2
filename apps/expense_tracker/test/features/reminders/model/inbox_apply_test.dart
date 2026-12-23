import 'dart:convert';
import 'dart:typed_data';

import 'package:expense_tracker/src/app/ledger_session.dart' show inboxBookOf;
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/reminders/model/inbox_apply.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault/backup_security.dart';

void main() {
  Recurring item(String id, int day, {bool active = true}) => Recurring(
    id: id,
    name: id,
    amount: 500,
    day: day,
    account: 'bank',
    category: '居家',
    active: active,
    start: DateTime.utc(2026, 10, day),
  );

  Ledger book() => Ledger(
    today: DateTime.utc(2026, 10, 12),
    accounts: const [Account('bank', '銀行', AccountKind.bank, 50000)],
    categories: [Category('居家', 'home', 0xFF5B8DB0)],
    entries: const [],
    holdings: const [],
    budgets: const [],
    recurring: [item('rent', 5), item('gym', 10, active: false)],
  );

  InboxItem confirm(String id, String day) => (
    name: '$id-$day.json',
    plain: Uint8List.fromList(
      utf8.encode('{"kind":"confirm","recurring":"$id","day":"$day"}'),
    ),
  );

  test('a confirmation books its day once; the rest is listed', () {
    final ledger = book();
    final outcome = applyInbox([
      confirm('rent', '2026-10-05'),
      // Tapped twice: the day is booked already, let go.
      confirm('rent', '2026-10-05'),
      confirm('gym', '2026-10-10'),
      confirm('gone', '2026-10-07'),
      (name: 'old.json', plain: null),
    ], inboxBookOf(ledger));
    expect(outcome.booked, 1);
    final rent = ledger.entries.all.single;
    expect((rent.recurring, rent.date), ('rent', DateTime.utc(2026, 10, 5)));
    expect(outcome.review, hasLength(3));
    expect(outcome.review[0], contains('已暫停'));
    expect(outcome.review[1], contains('已刪除'));
    expect(outcome.review[2], contains('1 則'));
  });

  test('a confirmation the ledger refuses is listed, not booked', () {
    // US\$5.00 monthly on the 5th, no rate known: no NT\$ amount (LOG-02).
    final ledger = Ledger(
      today: DateTime.utc(2026, 10, 12),
      accounts: const [
        Account('usd', '美元', AccountKind.bank, 10000, currency: 'USD'),
      ],
      categories: [Category('居家', 'home', 0xFF5B8DB0)],
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: [
        Recurring(
          id: 'sub',
          name: '訂閱',
          amount: 500,
          day: 5,
          account: 'usd',
          category: '居家',
          start: DateTime.utc(2026, 10, 5),
        ),
      ],
    );
    final outcome = applyInbox([
      confirm('sub', '2026-10-05'),
    ], inboxBookOf(ledger));
    expect(outcome.booked, 0);
    expect(ledger.entries.all, isEmpty);
    expect(outcome.review, ['「訂閱」10/5 沒有入帳：還沒有匯率，請輸入折合新台幣的金額']);
  });

  group('an entry recorded again', () {
    Entry breakfast({String account = 'bank'}) => Entry(
      id: 'e1',
      date: DateTime.utc(2026, 10, 8),
      type: EntryType.expense,
      amount: 65,
      account: account,
      category: '飲食',
      merchant: '早餐店',
      note: '加蛋',
      tags: const ['早餐'],
    );

    Ledger bookWith(List<Entry> entries, {List<Account> accounts = const []}) =>
        Ledger(
          today: DateTime.utc(2026, 10, 12),
          accounts: [
            const Account('bank', '銀行', AccountKind.bank, 50000),
            ...accounts,
          ],
          categories: [Category('飲食', 'food', 0xFF5C9A83)],
          entries: entries,
          holdings: const [],
          budgets: const [],
          recurring: const [],
        );

    InboxItem again(String id, String day, {String name = '2026-10-11-ab'}) => (
      name: '$name.json',
      plain: Uint8List.fromList(
        utf8.encode('{"kind":"again","entry":"$id","day":"$day"}'),
      ),
    );

    test('is written on the day it was asked for, as 記一筆 starts from it', () {
      final ledger = bookWith([breakfast()]);
      final outcome = applyInbox([
        again('e1', '2026-10-11'),
      ], inboxBookOf(ledger));
      final made = outcome.recorded.single;
      expect(
        (made.date, made.amount, made.account, made.category, made.merchant),
        (DateTime.utc(2026, 10, 11), 65, 'bank', '飲食', '早餐店'),
      );
      // What was special to that day stays with it.
      expect(made.note, isEmpty);
      expect(made.tags, isEmpty);
      expect(ledger.entries.byId(made.id), isNotNull);
      expect(outcome.booked, 0);
      expect(outcome.review, isEmpty);
    });

    test('can be taken back', () {
      final ledger = bookWith([breakfast()]);
      final outcome = applyInbox([
        again('e1', '2026-10-11'),
      ], inboxBookOf(ledger));
      outcome.takeBack!();
      expect([for (final e in ledger.entries.all) e.id], ['e1']);
    });

    test('is written once though the same item is read twice: the app '
        'stopped before the inbox was emptied', () {
      final ledger = bookWith([breakfast()]);
      applyInbox([again('e1', '2026-10-11')], inboxBookOf(ledger));
      final second = applyInbox([
        again('e1', '2026-10-11'),
      ], inboxBookOf(ledger));
      expect(second.recorded, isEmpty);
      expect(second.takeBack, isNull);
      expect(ledger.entries.all, hasLength(2));
      // Another item, another day: another entry.
      applyInbox([
        again('e1', '2026-10-12', name: '2026-10-12-cd'),
      ], inboxBookOf(ledger));
      expect(ledger.entries.all, hasLength(3));
    });

    test('is listed, not written, when it is gone or its account is put '
        'away', () {
      const old = Account('old', '舊帳戶', AccountKind.bank, 0, archived: true);
      final ledger = bookWith([breakfast(account: 'old')], accounts: [old]);
      final outcome = applyInbox([
        again('gone', '2026-10-11', name: 'a'),
        again('e1', '2026-10-11', name: 'b'),
      ], inboxBookOf(ledger));
      expect(outcome.recorded, isEmpty);
      expect(outcome.takeBack, isNull);
      expect(outcome.review, [
        '要再記一次的那筆已經刪掉了，沒有記下',
        '「早餐店」10/11 沒有記下：原本的帳戶已封存',
      ]);
      expect(ledger.entries.all, hasLength(1));
    });
  });
}
