import 'package:expense_tracker/src/core/ledger/models/models.dart';
import 'package:expense_tracker/src/core/ledger/repositories/category_repository.dart';
import 'package:flutter_test/flutter_test.dart';

Category _c(
  String name, {
  String? id,
  int? place,
  String? parent,
  bool income = false,
  bool archived = false,
  List<String> standsFor = const [],
}) => Category(
  name,
  'other',
  0xFF000000,
  id: id ?? 'id-$name',
  place: place,
  parent: parent,
  income: income,
  archived: archived,
  standsFor: standsFor,
);

List<String> _names(CategoryRepository r) => [for (final c in r.all) c.name];

void main() {
  test('the placed categories come first by place, the others in order', () {
    final categories = CategoryRepository([
      _c('甲'),
      _c('乙', place: 1),
      _c('丙'),
      _c('丁', place: 0),
    ]);
    expect(_names(categories), ['丁', '乙', '甲', '丙']);
  });

  test('a name the book has no category for reads as an unknown one', () {
    final categories = CategoryRepository([_c('飲食')]);
    expect(categories.byName('飲食').id, 'id-飲食');
    final unknown = categories.byName('已刪除');
    expect((unknown.name, unknown.id), ('已刪除', ''));
  });

  test('the list handed out cannot change the repository', () {
    final categories = CategoryRepository([_c('飲食')]);
    expect(() => categories.all.add(_c('交通')), throwsUnsupportedError);
    expect(_names(categories), ['飲食']);
  });

  test('new entries are offered the open categories of their kind', () {
    final categories = CategoryRepository([
      _c('飲食'),
      _c('舊的', archived: true),
      _c('薪水', income: true),
    ]);
    expect(
      [for (final c in categories.forEntries(income: false)) c.name],
      ['飲食'],
    );
    expect(
      [for (final c in categories.forEntries(income: true)) c.name],
      ['薪水'],
    );
  });

  test('a name kept by the book or already taken is not free', () {
    final categories = CategoryRepository([_c('飲食')]);
    for (final name in [
      '',
      '  ',
      allSpending,
      allInvesting,
      transferCategory,
      '#家用',
    ]) {
      expect(categories.isNameFree(name), isFalse, reason: name);
    }
    expect(categories.isNameFree('飲食'), isFalse);
    expect(categories.isNameFree(' 飲食 '), isFalse);
    expect(categories.isNameFree('飲食', except: '飲食'), isTrue);
    expect(categories.isNameFree('交通'), isTrue);
  });

  test('a name taken is taken in any capitals', () {
    final categories = CategoryRepository([_c('CoffeeT'), _c('飲食')]);
    expect(categories.isNameFree('coffeet'), isFalse);
    expect(categories.isNameFree('COFFEET', except: '飲食'), isFalse);
    // Its own capitals can still be changed.
    expect(categories.isNameFree('coffeet', except: 'CoffeeT'), isTrue);
  });

  test('the index follows an added category', () {
    final categories = CategoryRepository([_c('飲食')]);
    expect(categories.byName('交通').id, '');
    categories.add(_c('交通'));
    expect(categories.byName('交通').id, 'id-交通');
    categories.addAll([_c('娛樂'), _c('居家')]);
    expect(_names(categories), ['飲食', '交通', '娛樂', '居家']);
    expect(categories.byName('居家').id, 'id-居家');
  });

  test('placing returns only the moved ones and reorders the rest', () {
    final categories = CategoryRepository([
      _c('甲', place: 0),
      _c('乙'),
      _c('丙'),
    ]);
    final moved = categories.place(['丙', '甲', '不存在']);
    expect([for (final c in moved) (c.name, c.place)], [('丙', 0), ('甲', 1)]);
    expect(_names(categories), ['丙', '甲', '乙']);
    expect(categories.place(['丙', '甲']), isEmpty);
  });

  test('a replaced category keeps its id and, when given none, its place', () {
    final categories = CategoryRepository([_c('飲食', place: 3)]);
    final kept = categories.replace('飲食', _c('飲食', id: 'other'))!;
    expect((kept.id, kept.place), ('id-飲食', 3));
    expect(categories.byName('飲食').id, 'id-飲食');
    final moved = categories.replace('飲食', _c('飲食', place: 0))!;
    expect(moved.place, 0);
    expect(categories.replace('不存在', _c('不存在')), isNull);
  });

  test('a rename reaches the category and those under it', () {
    final categories = CategoryRepository([
      _c('飲食'),
      _c('早餐', parent: '飲食'),
      _c('交通'),
    ]);
    categories.rename('飲食', '吃飯');
    expect(_names(categories), ['吃飯', '早餐', '交通']);
    expect(categories.byName('早餐').parent, '吃飯');
    expect(categories.byName('吃飯').id, 'id-飲食');
    expect(categories.byName('飲食').id, '');
  });

  test('a merged category is gone and those under it stand alone', () {
    final categories = CategoryRepository([
      _c('飲食'),
      _c('早餐', parent: '飲食'),
      _c('交通'),
    ]);
    categories.removeMerged('飲食');
    expect(_names(categories), ['早餐', '交通']);
    expect(categories.byName('早餐').parent, isNull);
    expect(categories.byName('飲食').id, '');
  });

  test('one put back stands where it came, a dragged one in its place', () {
    final categories = CategoryRepository([
      _c('甲'),
      _c('乙'),
      _c('丙'),
      _c('丁', place: 1),
    ]);
    final gone = {
      for (final name in ['甲', '乙', '丁'])
        name: categories.removeMerged(name).removed!,
    };
    categories.add(_c('戊', place: 1));
    categories.putBack(gone['乙']!);
    categories.putBack(gone['丁']!);
    categories.putBack(gone['甲']!);
    // 丁 came before 戊, which shares its place.
    expect(_names(categories), ['丁', '戊', '甲', '乙', '丙']);
    expect(categories.byName('甲').id, 'id-甲');
  });

  test('one taken away before the book was read again still goes back where '
      'it stood', () {
    final categories = CategoryRepository([
      _c('甲'),
      _c('乙', place: 3),
      _c('丙'),
      _c('丁'),
    ]);
    final gone = categories.removeMerged('丙').removed!;
    categories.replaceWith(
      CategoryRepository([_c('甲'), _c('乙', place: 3), _c('丁')]),
    );
    categories.putBack(gone);
    expect(_names(categories), ['乙', '甲', '丙', '丁']);
  });

  test('replacing everything takes the order given and a fresh index', () {
    final categories = CategoryRepository([_c('飲食')]);
    expect(categories.byName('飲食').id, 'id-飲食');
    categories.replaceWith(CategoryRepository([_c('乙'), _c('甲')]));
    expect(_names(categories), ['乙', '甲']);
    expect(categories.byName('飲食').id, '');
  });

  group('the names the app books under by itself', () {
    /// What each category of [r] stands for, those that stand for any.
    Map<String, List<String>> stand(CategoryRepository r) => {
      for (final c in r.all)
        if (c.standsFor.isNotEmpty) c.name: c.standsFor,
    };

    test('go under the one so called, else the one standing for it, else '
        'themselves', () {
      final r = CategoryRepository([
        _c('飲食'),
        _c('雜項', standsFor: ['其他支出']),
      ]);
      expect((r.standing('其他支出'), r.standing('其他收入')), ('雜項', '其他收入'));
      r.add(_c('其他支出'));
      expect(r.standing('其他支出'), '其他支出');
      expect(r.standingFor('其他支出')?.name, '雜項');
      r.removeMerged('其他支出');
      expect(r.standing('其他支出'), '雜項');
    });

    test('follow a rename of the one so called, however often', () {
      final r = CategoryRepository([_c('其他支出'), _c('飲食')]);
      expect(r.rename('其他支出', '雜項'), isEmpty);
      expect(stand(r), {
        '雜項': ['其他支出'],
      });
      r.rename('雜項', '零碎');
      expect(stand(r), {
        '零碎': ['其他支出'],
      });
      r.rename('飲食', '餐費');
      expect(stand(r).keys, ['零碎'], reason: 'no name the app uses');
      r.rename('零碎', '其他支出');
      expect(stand(r), isEmpty, reason: 'it is called so again');
    });

    test('go to the latest one renamed, which the earlier one gives up', () {
      final r = CategoryRepository([_c('其他支出')])..rename('其他支出', '雜項');
      r.add(_c('其他支出', id: 'again'));
      expect(stand(r).keys, ['雜項']);
      final gaveUp = r.rename('其他支出', '別的');
      expect(
        [for (final c in gaveUp) (c.name, c.standsFor.length)],
        [('雜項', 0)],
      );
      expect(stand(r), {
        '別的': ['其他支出'],
      });
    });

    test('are of one side: an income category called 其他支出 is none', () {
      final r = CategoryRepository([_c('其他支出', income: true), _c('其他收入')])
        ..rename('其他支出', '雜項')
        ..rename('其他收入', '外快');
      expect(stand(r), isEmpty);
      final income = CategoryRepository([
        _c('其他收入', income: true),
        _c('股息收入', income: true),
      ])..rename('其他收入', '外快');
      income.rename('股息收入', '配息');
      expect(stand(income), {
        '外快': ['其他收入'],
        '配息': ['股息收入'],
      });
      income.removeMerged('配息', into: '外快');
      expect(stand(income), {
        '外快': ['其他收入', '股息收入'],
      });
    });

    test('go with a merge, its own name too, and with the next one', () {
      final r = CategoryRepository([_c('其他支出'), _c('飲食'), _c('購物'), _c('交通')]);
      final (:removed, :freed, :stood) = r.removeMerged('其他支出', into: '飲食');
      expect(removed?.name, '其他支出');
      expect(freed, isEmpty);
      expect([for (final c in stood) c.name], ['飲食']);
      r.removeMerged('飲食', into: '購物');
      expect(stand(r), {
        '購物': ['其他支出'],
      });
      expect(r.removeMerged('交通', into: '購物').stood, isEmpty);
    });

    test('merged into the one so called, leave nobody standing for it', () {
      final r = CategoryRepository([
        _c('雜項', standsFor: ['其他支出']),
        _c('其他支出'),
      ]);
      r.removeMerged('雜項', into: '其他支出');
      expect(stand(r), isEmpty);
    });

    test('stay with a category edited, whatever the form built', () {
      final r = CategoryRepository([
        _c('雜項', standsFor: ['其他支出']),
      ]);
      expect(r.replace('雜項', _c('雜項', id: 'x'))?.standsFor, ['其他支出']);
    });

    test('are given and taken by name; who stood for none is not changed', () {
      final r = CategoryRepository([
        _c('甲', standsFor: ['其他支出', '其他收入']),
        _c('乙'),
      ]);
      expect(r.unstand('id-乙', ['其他支出']), isNull);
      expect(r.unstand('gone', ['其他支出']), isNull);
      expect(r.unstand('id-甲', ['其他支出'])?.standsFor, ['其他收入']);
      expect(r.standing('其他支出'), '其他支出');
      expect(r.stand('id-乙', const []), isEmpty);
      expect(
        [
          for (final c in r.stand('id-乙', ['其他收入'])) c.name,
        ],
        ['甲', '乙'],
      );
      expect(r.stand('id-乙', ['其他收入']), isEmpty);
      expect(r.standing('其他收入'), '乙');
    });
  });
}
