import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:domain/credit_cards.dart' show CardScheduleChange;
import 'package:ledger_accounts/model/account.dart';
import 'package:ledger_entries/model.dart' show AccountKind, homeCode;
import 'package:test/test.dart';

void main() {
  test('what a card owed when added is after a close only until it is '
      'billed, and no more than its opening', () {
    final day = DateTime.utc(2027, 1, 1);
    final before = DateTime.utc(2026, 12, 7);
    Account card(int opening, int owed) => Account(
      'card',
      '卡',
      AccountKind.card,
      opening,
      unbilledOpening: (owed: owed, on: day),
    );
    expect(card(-5000, 3000).openedAfter(before), 3000);
    expect(card(-5000, 3000).openedAfter(day), 0);
    expect(card(-2000, 3000).openedAfter(before), 2000);
    expect(card(300, 3000).openedAfter(before), 0);
    expect(
      card(-5000, 3000)
          .copyWith(cleared: {AccountOptional.unbilledOpening})
          .openedAfter(before),
      0,
    );
  });

  final day = DateTime.utc(2026, 3, 5);
  final change = CardScheduleChange(
    until: BusinessDate(2026, 4, 5),
    closingDay: 5,
    dueDay: 20,
  );
  final card = Account(
    'card',
    '信用卡',
    AccountKind.card,
    -100,
    icon: 'card',
    closingDay: 5,
    dueDay: 20,
    limit: 50000,
    currency: 'USD',
    closes: {day: day},
    history: [change],
    principal: 7,
    place: 2,
    color: 0xFF000000,
    brokerDiscount: 6000,
    lastFour: '0012',
  );

  test('an account is in NT\$, open and counted, with no closes, unless '
      'told otherwise', () {
    const cash = Account('cash', '現金', AccountKind.cash, 0);
    expect(
      (cash.currency, cash.foreign, cash.archived, cash.inNetWorth),
      (homeCode, false, false, true),
    );
    expect(cash.closes, isEmpty);
    expect(cash.history, isEmpty);
    expect(card.foreign, isTrue);
  });

  test('copyWith keeps every field not given, and its id and currency', () {
    final same = card.copyWith();
    expect(
      (
        same.id,
        same.name,
        same.kind,
        same.opening,
        same.icon,
        same.closingDay,
        same.dueDay,
        same.limit,
        same.archived,
        same.inNetWorth,
        same.currency,
        same.principal,
        same.place,
        same.color,
        same.brokerDiscount,
        same.lastFour,
      ),
      (
        'card',
        '信用卡',
        AccountKind.card,
        -100,
        'card',
        5,
        20,
        50000,
        false,
        true,
        'USD',
        7,
        2,
        0xFF000000,
        6000,
        '0012',
      ),
    );
    expect(same.closes, {day: day});
    expect(same.history, [change]);
  });

  test('copyWith takes each field given', () {
    final other = card.copyWith(
      name: '卡',
      kind: AccountKind.bank,
      opening: 1,
      icon: 'bank',
      closingDay: 6,
      dueDay: 21,
      limit: 1,
      archived: true,
      inNetWorth: false,
      closes: const {},
      history: const [],
      principal: 8,
      place: 3,
      color: 1,
      brokerDiscount: 2800,
      lastFour: '3456',
    );
    expect(
      (
        other.name,
        other.kind,
        other.opening,
        other.icon,
        other.closingDay,
        other.dueDay,
        other.limit,
        other.archived,
        other.inNetWorth,
        other.principal,
        other.place,
        other.color,
        other.brokerDiscount,
      ),
      ('卡', AccountKind.bank, 1, 'bank', 6, 21, 1, true, false, 8, 3, 1, 2800),
    );
    expect(other.closes, isEmpty);
    expect(other.history, isEmpty);
    expect(other.lastFour, '3456');
  });

  test('copyWith empties a field named in cleared, and keeps the rest', () {
    final plain = card.copyWith(
      cleared: AccountOptional.values.toSet(),
      name: '舊卡',
    );
    expect(
      (
        plain.icon,
        plain.closingDay,
        plain.dueDay,
        plain.limit,
        plain.principal,
        plain.place,
        plain.color,
        plain.brokerDiscount,
        plain.lastFour,
      ),
      (null, null, null, null, null, null, null, null, null),
    );
    expect((plain.id, plain.name, plain.opening), ('card', '舊卡', -100));
    // Only the one named: a card's limit taken off keeps its days.
    final noLimit = card.copyWith(cleared: {AccountOptional.limit});
    expect((noLimit.limit, noLimit.closingDay, noLimit.dueDay), (null, 5, 20));
    // Cleared wins over a value given alongside it.
    expect(
      card.copyWith(limit: 9, cleared: {AccountOptional.limit}).limit,
      isNull,
    );
  });

  test('the last four of a card are four digits and nothing else', () {
    expect(['0012', '9999'].every(LastFour.holds), isTrue);
    expect('0012', hasLength(LastFour.length));
    for (final not in ['', '123', '12345', '12a4', ' 123', '１２３４', '1234\n']) {
      expect(LastFour.holds(not), isFalse, reason: '「$not」');
    }
    expect(LastFour.read(' 0012 '), '0012');
    expect(LastFour.read('12 34'), isNull);
    expect(LastFour.read(''), isNull);
  });

  test('a card is named by more than one last four', () {
    expect(LastFour.readAll('1234、5678'), ['1234', '5678']);
    expect(LastFour.readAll(' 1234,5678 1234 '), ['1234', '5678']);
    expect(LastFour.readAll(''), isEmpty);
    expect(LastFour.readAll('1234、56'), isNull);
    const card = Account('c', '卡', AccountKind.card, 0, lastFour: '1234');
    expect(card.fours, ['1234']);
    final both = card.withFours(['1234', '5678']);
    expect(
      [both.lastFour, both.moreFours],
      [
        '1234',
        ['5678'],
      ],
    );
    expect(both.copyWith(name: '新卡').fours, ['1234', '5678']);
    expect(both.withFours(const []).fours, isEmpty);
    expect(both.withFours(['5678']).fours, ['5678']);
  });
}
