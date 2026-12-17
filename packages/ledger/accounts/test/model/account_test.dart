import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:domain/credit_cards.dart' show CardScheduleChange;
import 'package:ledger_accounts/model/account.dart';
import 'package:ledger_entries/model.dart' show AccountKind, homeCode;
import 'package:test/test.dart';

void main() {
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
      ),
      (null, null, null, null, null, null, null, null),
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
}
