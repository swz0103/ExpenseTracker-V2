import 'package:ledger_accounts/model/category.dart';
import 'package:ledger_entries/model.dart';
import 'package:test/test.dart';

/// A repayment into [loan] on [day] whose fee was kept as [feeAs].
Entry _paid(String loan, DateTime day, String feeAs) => Entry(
  id: '$loan$day$feeAs',
  date: day,
  type: EntryType.transfer,
  amount: 1000,
  account: 'bank',
  to: loan,
  fee: 10,
  feeAs: feeAs,
);

void main() {
  final today = DateTime.utc(2026, 5, 1);

  test('a new book starts with nine categories, each with an id of its '
      'own', () {
    final starters = starterCategories();
    expect(starters, hasLength(9));
    expect([for (final c in starters) c.income].where((i) => i), hasLength(3));
    expect({for (final c in starters) c.id}, hasLength(9));
  });

  test('an unknown name is grey, with no id; a copy keeps what it is not '
      'told to change', () {
    const unknown = Category.unknown('舊分類');
    expect((unknown.id, unknown.icon, unknown.place), ('', 'other', null));
    expect((unknown.income, unknown.archived), (false, false));
    final c = Category('午餐', 'food', 1, id: 'c1', parent: 'p', place: 2);
    final moved = c.copyWith(name: '早餐', archived: true, place: 3);
    expect(
      (moved.id, moved.name, moved.parent, moved.archived, moved.place),
      ('c1', '早餐', 'p', true, 3),
    );
    expect(c.copyWith(clearParent: true).parent, isNull);
    expect(c.withId('c2').id, 'c2');
    expect(c.withId('c2').name, '午餐');
  });

  test('what the app books by itself goes under the category so called, else '
      'the one standing for it, else the name itself', () {
    final renamed = Category('雜項', 'other', 1, standsFor: const [feeCategory]);
    final other = Category('飲食', 'food', 1);
    expect(standingName([other], feeCategory), '其他支出');
    expect(standingName([other, renamed], feeCategory), '雜項');
    expect(standingName([other, renamed], otherIncomeCategory), '其他收入');
    expect(
      standingName([renamed, Category(feeCategory, 'other', 1)], feeCategory),
      '其他支出',
    );
  });

  test('what a category stands for is kept through a copy', () {
    expect(const Category.unknown('舊分類').standsFor, isEmpty);
    expect(Category('雜項', 'other', 1).standsFor, isEmpty);
    final c = Category('雜項', 'other', 1, standsFor: const [feeCategory]);
    expect(c.withId('x').standsFor, ['其他支出']);
    expect(c.copyWith(name: '零碎').standsFor, ['其他支出']);
    expect(c.copyWith(standsFor: const []).standsFor, isEmpty);
  });

  test('a loan\'s own latest interest decides, though another loan\'s is '
      'newer', () {
    final entries = [
      _paid('other', DateTime.utc(2026, 4, 20), '別的'),
      _paid('mine', DateTime.utc(2026, 4, 10), '房貸利息'),
    ];
    Category? spending(String name) => Category(name, 'coins', 1);
    String? under(String loan) =>
        loanInterestCategory(spending, entries, loan: loan, today: today).name;
    expect(under('mine'), '房貸利息');
    expect(under('other'), '別的');
    expect(under('third'), '別的');
  });

  test('a loan\'s interest goes under the category its latest interest '
      'went under, else any loan\'s, else the first name free', () {
    final kept = {
      '貸款利息': Category('貸款利息', 'coins', 1),
      '利息': Category('利息', 'income', 1, income: true),
    };
    Category? named(String name) => kept[name];
    final older = _paid('car', DateTime.utc(2026, 1, 5), '貸款利息');
    final later = _paid('car', DateTime.utc(2026, 9, 5), '貸款利息');
    expect(
      loanInterestCategory(named, [later, older], loan: 'car', today: today),
      (name: '貸款利息', add: null),
    );
    expect(loanInterestCategory(named, [older], loan: 'home', today: today), (
      name: '貸款利息',
      add: null,
    ));
    expect(loanInterestCategory(named, const [], loan: 'home', today: today), (
      name: '貸款利息',
      add: null,
    ));
    final none = loanInterestCategory(
      (_) => null,
      const [],
      loan: 'home',
      today: today,
    );
    expect(none.name, '利息');
    expect(none.add?.icon, 'coins');
    expect(
      loanInterestCategory(
        (name) => Category(name, 'income', 1, income: true),
        const [],
        loan: 'home',
        today: today,
      ),
      (name: null, add: null),
    );
  });

  test('an import finds the interest category among those it adds, and '
      'adds one it lacks', () {
    final adding = <Category>[];
    Category byName(String name) => Category.unknown(name);
    expect(
      loanInterestAmong(byName, const [], adding, loan: 'l', today: today),
      '利息',
    );
    expect([for (final c in adding) c.name], ['利息']);
    expect(
      loanInterestAmong(byName, const [], adding, loan: 'l', today: today),
      '利息',
    );
    expect(adding, hasLength(1));
    expect(
      loanInterestAmong(
        (name) => Category(name, 'coins', 1),
        const [],
        [],
        loan: 'l',
        today: today,
      ),
      '利息',
    );
  });
}
