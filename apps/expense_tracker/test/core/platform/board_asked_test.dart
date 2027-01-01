import 'dart:io';

import 'package:core/foundation_values.dart';
import 'package:expense_tracker/src/core/platform/board_asked.dart';
import 'package:expense_tracker/src/core/platform/memory_keystore.dart';
import 'package:expense_tracker/src/core/platform/state_files.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final monday = BusinessDate(2026, 12, 14);
  final tuesday = BusinessDate(2026, 12, 15);

  test('the stocks answered for hold for their session alone', () {
    final asked = BoardAsked();
    expect(asked.has('2330', monday), isFalse);
    asked
      ..answered(['2330'], monday)
      ..answered(['6488'], monday);
    expect(asked.has('2330', monday), isTrue);
    expect(asked.has('6488', monday), isTrue);
    expect(asked.has('2317', monday), isFalse);
    // The next session: each is to be asked for again.
    expect(asked.has('2330', tuesday), isFalse);
    asked.answered(['2317'], tuesday);
    expect(asked.has('2317', tuesday), isTrue);
    expect(asked.has('2330', tuesday), isFalse);
    // None answered: nothing noted.
    asked.answered(const [], BusinessDate(2026, 12, 16));
    expect(asked.has('2317', tuesday), isTrue);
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
    first.answered(['2330'], monday);
    await first.saved;
    expect((await start()).has('2330', monday), isTrue);
    for (final file in folder.listSync().whereType<File>()) {
      if (file.path.endsWith('.json')) {
        expect(file.readAsStringSync(), isNot(contains('2330')));
      }
    }
  });
}
