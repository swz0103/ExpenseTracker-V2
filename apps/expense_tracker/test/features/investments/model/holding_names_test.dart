import 'dart:io';

import 'package:expense_tracker/src/app/ledger_investments.dart';
import 'package:expense_tracker/src/app/saved_choices.dart';
import 'package:expense_tracker/src/features/investments/model/holding_names.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/seeded_book.dart' show emptyBook;

/// The short names given to stocks on 投資 (改簡稱): kept on this phone,
/// sealed, and heard by the page.
void main() {
  late Directory directory;
  setUp(() => directory = Directory.systemTemp.createTempSync('names-'));
  tearDown(() => directory.deleteSync(recursive: true));

  File settings(String name) => File('${directory.path}/settings/$name');

  Future<SavedChoices> open() async {
    final choices = await SavedChoices.open(directory);
    await choices.saved;
    return choices;
  }

  test('a name is kept sealed, never plain, and is back at the next start; '
      'taken away, nothing is left of it', () async {
    final first = await open();
    first.holdingNames
      ..keep('2330', '護國神山')
      ..keep('0050', '大盤')
      ..keep('2330', '台積');
    await first.saved;
    expect(
      settings('investments.json').readAsStringSync(),
      allOf(isNot(contains('2330')), isNot(contains('台積'))),
    );
    expect(settings('investments.sealed').existsSync(), isTrue);

    final again = await open();
    expect(again.holdingNames.nameOf('2330'), '台積');
    expect(again.holdingNames.nameOf('0050'), '大盤');
    expect(again.holdingNames.nameOf('2317'), isNull);
    again.holdingNames
      ..keep('2330', null)
      ..keep('0050', null);
    await again.saved;
    expect(settings('investments.sealed').existsSync(), isFalse);
    expect((await open()).holdingNames.nameOf('2330'), isNull);
  });

  test('a change is told, and the same name again is not', () {
    final names = HoldingNames();
    var told = 0;
    names.watch(const {HoldingNamesTopic.names}).addListener(() => told++);
    names.keep('2330', '台積');
    expect(told, 1);
    names.keep('2330', '台積');
    expect(told, 1);
    names.keep('2330', null);
    expect(told, 2);
  });

  test('投資 reads, keeps and hears them; with none kept it has none', () {
    final names = HoldingNames();
    final kept = LedgerInvestments(emptyBook(), names: names).shortNames!;
    var heard = 0;
    void hear() => heard++;
    kept.addListener(hear);
    kept.keep('2330', '台積');
    expect(kept.of('2330'), '台積');
    expect(names.nameOf('2330'), '台積');
    expect(heard, 1);
    kept.removeListener(hear);
    kept.keep('2330', null);
    expect(heard, 1);
    expect(LedgerInvestments(emptyBook()).shortNames, isNull);
  });
}
