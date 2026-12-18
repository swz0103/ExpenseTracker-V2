import 'dart:convert';
import 'dart:io';

import 'package:expense_tracker/src/core/ledger/review/old_shapes.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/category_refs.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/record_json.dart';
import 'package:expense_tracker/src/core/ledger/persistence/record_version.dart';
import 'package:flutter_test/flutter_test.dart';

import 'awkward_book.dart';

void main() {
  late Directory scratch;
  setUp(() => scratch = Directory.systemTemp.createTempSync('awkward-'));
  tearDown(() => scratch.deleteSync(recursive: true));

  test('writes the kept book', () {
    final categories = awkwardCategories();
    final refs = CategoryRefs(categories);
    String row(Map<String, Object?> json) =>
        jsonEncode({...json, '_v': recordVersion});
    File(keptFile).writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert({
        'account': [for (final a in awkwardAccounts) row(accountToJson(a))],
        'category': [for (final c in categories) row(categoryToJson(c, refs))],
        'entry': [
          for (final e in [...fitting, ...oldShapes]) row(entryToJson(e, refs)),
        ],
      }),
    );
  }, skip: Platform.environment['MAKE_FIXTURES'] == null);

  test('the kept book of awkward shapes: each old shape listed once for '
      'review', () async {
    final ledger = await openKept(scratch);
    expect(ledger.entries.all.length, fitting.length + oldShapes.length);
    final listed = <OldShape, int>{};
    for (final r in ledger.recordsNeedingReview()) {
      listed[r.shape] = (listed[r.shape] ?? 0) + 1;
    }
    expect(listed, {for (final shape in OldShape.values) shape: 1});
  });

  test('the shapes that fit need no review', () {
    final ledger = Ledger(
      today: day(10, 4),
      accounts: awkwardAccounts,
      categories: awkwardCategories(),
      entries: fitting,
      holdings: const [],
      budgets: const [],
      recurring: const [],
    );
    expect(ledger.recordsNeedingReview(), isEmpty);
    expect([
      for (final e in fitting)
        ...OldShapes(
          accounts: awkwardAccounts,
          categories: awkwardCategories(),
        ).of(e),
    ], isEmpty);
  });
}
