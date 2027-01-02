import 'dart:io';

import 'package:core/foundation_values.dart';
import 'package:expense_tracker/src/core/formatting/json_fields.dart';
import 'package:expense_tracker/src/core/platform/board_asked.dart';
import 'package:expense_tracker/src/core/platform/memory_keystore.dart';
import 'package:expense_tracker/src/core/platform/state_files.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final monday = BusinessDate(2026, 12, 14);
  final tuesday = BusinessDate(2026, 12, 15);
  // 15:00 and 16:00 in Taipei on Monday.
  final three = DateTime.utc(2026, 12, 14, 7);
  final four = DateTime.utc(2026, 12, 14, 8);

  test('the last answer for each stock holds for its session alone', () {
    final asked = BoardAsked();
    expect(asked.answerOf('2330', monday), isNull);
    asked
      ..answered({
        '2330': (left: 2, at: three),
        '6488': (left: 0, at: three),
      }, monday)
      ..answered({'2330': (left: 1, at: four)}, monday);
    expect(asked.answerOf('2330', monday), (left: 1, at: four));
    expect(asked.answerOf('6488', monday), (left: 0, at: three));
    expect(asked.answerOf('2317', monday), isNull);
    // The next session: nothing of it yet, and Monday's are let go of.
    expect(asked.answerOf('2330', tuesday), isNull);
    asked.answered({'2317': (left: 2, at: four)}, tuesday);
    expect(asked.answerOf('2317', tuesday), (left: 2, at: four));
    expect(asked.answerOf('2330', monday), isNull);
    // None answered: nothing noted.
    asked.answered(const {}, BusinessDate(2026, 12, 16));
    expect(asked.answerOf('2317', tuesday), (left: 2, at: four));
  });

  test('they are kept from one start to the next, sealed: the codes say '
      'what the book holds', () async {
    final folder = Directory.systemTemp.createTempSync('asked-');
    addTearDown(() => folder.deleteSync(recursive: true));
    Future<BoardAsked> start() async {
      final asked = BoardAsked();
      await asked.keepIn(
        (kept) => StateFiles(
          folder,
          BoardAsked.savedAs,
          MemoryKeystore.instance,
          kept,
        ),
      );
      return asked;
    }

    final first = await start();
    first.answered({'2330': (left: 1, at: three)}, monday);
    await first.saved;
    expect((await start()).answerOf('2330', monday), (left: 1, at: three));
    for (final file in folder.listSync().whereType<File>()) {
      if (file.path.endsWith('.json')) {
        expect(file.readAsStringSync(), isNot(contains('2330')));
      }
    }
  });

  test('an answer that cannot be read costs itself alone', () {
    BoardAsked read(Object? stocks) => BoardAsked()
      ..keepInMemory(
        const JsonFields({}),
        JsonFields({'boardSession': '2026-12-14', 'boardStocks': stocks}),
      );
    final some = read({
      '2330': {'left': 2, 'at': 'noon'},
      '2317': {'at': '2026-12-14T07:00:00.000Z'},
      '0050': 1,
      '6488': {'left': 2, 'at': '2026-12-14T07:00:00.000Z'},
    });
    for (final code in ['2330', '2317', '0050']) {
      expect(some.answerOf(code, monday), isNull, reason: code);
    }
    expect(some.answerOf('6488', monday), (left: 2, at: three));
    // A list of codes, no answers with them.
    expect(read(['2330']).answerOf('2330', monday), isNull);
  });
}
