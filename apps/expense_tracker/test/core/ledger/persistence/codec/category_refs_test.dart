import 'package:ledger_accounts/model/category.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/category_refs.dart';
import 'package:flutter_test/flutter_test.dart';

Category _category(String id, String name) =>
    Category(name, 'food', 0xFF000000, id: id);

void main() {
  group('namesToIds', () {
    String? idOf(String name) => const {'飲食': 'a', '交通': 'b'}[name];

    test('names a known category by id, everything else kept', () {
      expect(
        namesToIds('entry', {
          'id': 'e',
          'category': '飲食',
          'mood': 'happy',
          'parts': [
            {'name': '交通', 'amount': 1},
            {'name': '寵物', 'amount': 2},
          ],
        }, idOf),
        {
          'id': 'e',
          'categoryId': 'a',
          'mood': 'happy',
          'parts': [
            {'categoryId': 'b', 'amount': 1},
            {'name': '寵物', 'amount': 2},
          ],
        },
      );
      expect(
        namesToIds('trash', {
          'on': '2026-10-01',
          'entry': {'id': 'e', 'category': '交通'},
        }, idOf),
        {
          'on': '2026-10-01',
          'entry': {'id': 'e', 'categoryId': 'b'},
        },
      );
      expect(namesToIds('entry', {'id': 'e', 'feeAs': '飲食', 'fee': 5}, idOf), {
        'id': 'e',
        'feeAsId': 'a',
        'fee': 5,
      });
      expect(namesToIds('category', {'parent': '飲食'}, idOf), {'parentId': 'a'});
      expect(namesToIds('budget', {'category': '交通', 'limit': 9}, idOf), {
        'limit': 9,
        'categoryId': 'b',
      });
    });

    test('is null when nothing is named by a known name', () {
      expect(namesToIds('entry', {'category': '寵物'}, idOf), isNull);
      expect(namesToIds('entry', {'categoryId': 'a'}, idOf), isNull);
      expect(namesToIds('entry', {'feeAs': '利息'}, idOf), isNull);
      expect(namesToIds('recurring', {'category': 3}, idOf), isNull);
      expect(namesToIds('account', {'category': '飲食'}, idOf), isNull);
      expect(namesToIds('trash', {'entry': 'odd'}, idOf), isNull);
    });
  });

  test('an id and a name find each other', () {
    final refs = CategoryRefs([_category('a', '飲食'), _category('b', '交通')]);
    expect(refs.idOf('飲食'), 'a');
    expect(refs.nameOf('b'), '交通');
  });

  test(
    'a name no category has gives no id, and an id none has gives itself',
    () {
      final refs = CategoryRefs([_category('a', '飲食')]);
      expect(refs.idOf('已刪除'), isNull);
      expect(refs.nameOf('gone-id'), 'gone-id');
    },
  );

  test('an id shown for want of its category is that id, kept again', () {
    const id = '01a2d1f6-7054-7cf1-bdb5-2f2f44161c46';
    final refs = CategoryRefs([_category('a', '飲食')]);
    expect(refs.nameOf(id), id);
    expect(refs.idOf(id), id);
    // A name in the shape of one that a category has is that category's.
    refs.set(_category('b', id));
    expect(refs.idOf(id), 'b');
    for (final name in ['01a2d1f6', id.toUpperCase(), '$id ', '']) {
      expect(refs.idOf(name), isNull, reason: name);
    }
  });

  test('renaming a category moves its name, not its id', () {
    final refs = CategoryRefs([_category('a', '飲食')]);
    refs.set(_category('a', '吃飯'));
    expect(refs.nameOf('a'), '吃飯');
    expect(refs.idOf('吃飯'), 'a');
    expect(refs.idOf('飲食'), isNull);
  });

  test('a category taken out is no longer found', () {
    final refs = CategoryRefs([_category('a', '飲食')]);
    refs.remove('a');
    expect(refs.idOf('飲食'), isNull);
    expect(refs.nameOf('a'), 'a');
    refs.remove('a'); // twice is fine
  });

  test('two categories swapping names do not lose each other', () {
    final refs = CategoryRefs([_category('a', 'X'), _category('b', 'Y')]);
    refs.set(_category('a', 'Z'));
    refs.set(_category('b', 'X'));
    refs.set(_category('a', 'Y'));
    expect(refs.idOf('X'), 'b');
    expect(refs.idOf('Y'), 'a');
    expect(refs.idOf('Z'), isNull);
  });

  test('refs of no categories name every id as itself', () {
    final refs = CategoryRefs();
    expect(refs.nameOf('anything'), 'anything');
    expect(refs.idOf('name'), isNull);
  });

  group('a name a category stands for', () {
    Category renamed([List<String> standsFor = const ['其他支出']]) =>
        Category('雜項', 'other', 1, id: 'o', standsFor: standsFor);

    test('is that category, for what is booked; no other name of it is', () {
      final refs = CategoryRefs([_category('a', '飲食'), renamed()]);
      expect(refs.anyStanding, isTrue);
      expect((refs.idOf('其他支出'), refs.standing('其他支出')), ('o', '雜項'));
      expect(refs.idNamed('其他支出'), isNull);
      expect((refs.idNamed('雜項'), refs.standingFor('雜項')), ('o', null));
      expect((refs.idOf('其他收入'), refs.standing('其他收入')), (null, '其他收入'));
      // As the rows give it, before any category is built.
      final filled = CategoryRefs()
        ..fill(const [
          ('a', '飲食', []),
          ('o', '雜項', ['其他支出']),
        ]);
      expect((filled.idOf('其他支出'), filled.standing('其他支出')), ('o', '雜項'));
      filled.fill(const [('a', '飲食', [])]);
      expect((filled.anyStanding, filled.idOf('其他支出')), (false, null));
    });

    test('is the category so called while there is one, and that one again '
        'once it is gone', () {
      final refs = CategoryRefs([_category('x', '其他支出'), renamed()]);
      expect((refs.idOf('其他支出'), refs.standing('其他支出')), ('x', '其他支出'));
      expect(refs.standingFor('其他支出'), 'o');
      refs.remove('x');
      expect((refs.idOf('其他支出'), refs.standing('其他支出')), ('o', '雜項'));
    });

    test('goes with the one that takes it, in whatever order both are put '
        'in', () {
      final taker = Category('零碎', 'other', 1, id: 't', standsFor: ['其他支出']);
      for (final order in [
        [taker, renamed(const [])],
        [renamed(const []), taker],
      ]) {
        final refs = CategoryRefs([renamed()]);
        order.forEach(refs.set);
        expect(refs.standing('其他支出'), '零碎');
      }
      final refs = CategoryRefs([renamed()])..remove('o');
      expect(refs.anyStanding, isFalse);
    });

    test('is read from the row; what is no name there is passed over', () {
      expect(keptNames({'id': 'a', 'name': '飲食'}), isNotNull);
      final (id, name, standsFor) = keptNames({
        'id': 'o',
        'name': '雜項',
        'standsFor': ['其他支出', 3],
      })!;
      expect((id, name), ('o', '雜項'));
      expect(standsFor, ['其他支出']);
      expect(
        keptNames({'id': 'o', 'name': '雜項', 'standsFor': 'x'})!.$3,
        isEmpty,
      );
      for (final json in [
        null,
        'x',
        {'name': '雜項'},
        {'id': 'o', 'name': 3},
      ]) {
        expect(keptNames(json), isNull, reason: '$json');
      }
    });
  });
}
