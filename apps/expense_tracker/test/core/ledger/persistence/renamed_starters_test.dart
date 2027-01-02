import 'dart:convert';
import 'dart:io';

import 'package:expense_tracker/src/core/ledger/persistence/renamed_starters.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:storage/storage.dart';

/// Which category is a starter renamed before it was kept what it stands
/// for: one that can be nothing else, or none.
void main() {
  late Directory folder;
  late EncryptedDatabase store;
  setUp(() {
    folder = Directory.systemTemp.createTempSync('renamed-starters-');
    store = EncryptedDatabase.open(
      File('${folder.path}/l.db'),
      StorageKey.random(),
    );
  });
  tearDown(() {
    store.close();
    folder.deleteSync(recursive: true);
  });

  /// An id made [ms] after the book was, the [n]th.
  String id(int n, {int ms = 0}) {
    final at = (1790000000000 + ms).toRadixString(16).padLeft(12, '0');
    return '${at.substring(0, 8)}-${at.substring(8)}'
        '-7000-8000-${'$n'.padLeft(12, '0')}';
  }

  Map<String, Object?> category(
    int n,
    String name,
    String icon,
    int color, {
    int ms = 0,
    bool income = false,
    Map<String, Object?> more = const {},
  }) => {
    'id': id(n, ms: ms),
    'name': name,
    'icon': icon,
    'color': color,
    if (income) 'income': true,
    ...more,
  };
  Map<String, Object?> food() => category(1, '飲食日常', 'food', 0xFFD08B5B);
  Map<String, Object?> other(String name) =>
      category(2, name, 'other', 0xFFB07A8C, ms: 1);
  Map<String, Object?> dividend(String name) =>
      category(3, name, 'dividend', 0xFF5A6FA8, ms: 1, income: true);
  Map<String, Object?> income(String name) =>
      category(4, name, 'income', 0xFF4E8A9A, ms: 2, income: true);

  /// The book [given] its first categories, after [before] and ahead of a
  /// record of each of [after].
  void keep(
    List<Map<String, Object?>> given, {
    int before = 0,
    List<Map<String, Object?>> after = const [],
  }) => store.write((w) {
    for (var i = 0; i < before; i++) {
      w.put('entry', 'e$i', '{"id":"e$i"}');
    }
    for (final json in [...given, ...after]) {
      w.put('category', json['id']! as String, jsonEncode(json));
    }
  });

  test('each starter the app books under, renamed', () {
    keep([food(), other('雜項'), dividend('配息'), income('外快')]);
    expect(renamedStarters(store), [
      (id: id(2, ms: 1), name: '其他支出'),
      (id: id(4, ms: 2), name: '其他收入'),
      (id: id(3, ms: 1), name: '股息收入'),
    ]);
  });

  test('none while the book has the name, or one stands for it', () {
    keep([food(), other('其他支出'), dividend('股息收入'), income('其他收入')]);
    expect(renamedStarters(store), isEmpty);
    final standing = {
      ...other('雜項'),
      'standsFor': ['其他支出'],
    };
    store.write((w) => w.put('category', id(2, ms: 1), jsonEncode(standing)));
    expect(renamedStarters(store), isEmpty);
  });

  group('not certain, so none:', () {
    final rest = [dividend('股息收入'), income('其他收入')];
    for (final (what, given, before, after)
        in <
          (String, List<Map<String, Object?>>, int, List<Map<String, Object?>>)
        >[
          ('the starter deleted', [food(), ...rest], 0, const []),
          (
            'deleted, and one of its look made since',
            [food(), ...rest],
            0,
            [category(9, '寵物', 'other', 0xFFB07A8C, ms: 60000)],
          ),
          (
            'two that could be it',
            [
              food(),
              other('雜項'),
              category(9, '寵物', 'other', 0xFFB07A8C),
              ...rest,
            ],
            0,
            const [],
          ),
          (
            'given another icon',
            [
              food(),
              {...other('雜項'), 'icon': 'bag'},
              ...rest,
            ],
            0,
            const [],
          ),
          (
            'given another colour',
            [
              food(),
              {...other('雜項'), 'color': 0xFF5B8DB0},
              ...rest,
            ],
            0,
            const [],
          ),
          (
            'of income',
            [
              food(),
              {...other('雜項'), 'income': true},
              ...rest,
            ],
            0,
            const [],
          ),
          (
            'every starter deleted, and a file imported',
            [
              category(5, '寵物', 'other', 0xFFB07A8C, ms: 90000),
              category(6, '獎金', 'income', 0xFF4E8A9A, ms: 90000, income: true),
              category(7, '植物', 'other', 0xFFD08B5B, ms: 90000),
            ],
            0,
            const [],
          ),
          // A book from before categories had ids was given all of them at
          // once, after the records it had.
          (
            'ids given to a book in use',
            [food(), other('雜項'), ...rest],
            11,
            [],
          ),
          (
            'a category that cannot be read',
            [food(), other('雜項'), ...rest],
            0,
            [
              {'id': id(9), 'name': '其他支出', '_v': 99},
            ],
          ),
        ]) {
      test(what, () {
        keep(given, before: before, after: after);
        final found = [
          for (final f in renamedStarters(store))
            if (f.name == '其他支出') f,
        ];
        expect(found, isEmpty);
      });
    }
  });

  test('one of its look made later does not stand in its way', () {
    keep(
      [food(), other('雜項'), dividend('股息收入'), income('其他收入')],
      after: [category(9, '寵物', 'other', 0xFFB07A8C, ms: 60000)],
    );
    expect(renamedStarters(store), [(id: id(2, ms: 1), name: '其他支出')]);
  });

  test('an empty book has none', () {
    expect(renamedStarters(store), isEmpty);
  });
}
