import 'dart:async';
import 'dart:io';

import 'package:test/test.dart';
import 'package:vault/take_turns.dart';

void main() {
  test('one step at a time, in the order handed', () async {
    final inTurn = TakeTurns();
    final said = <String>[];
    final gates = [for (var i = 0; i < 3; i++) Completer<void>()];
    final done = [
      for (final (i, gate) in gates.indexed)
        inTurn(() async {
          said.add('$i starts');
          await gate.future;
          said.add('$i ends');
          return i;
        }),
    ];
    // Let go last first: each still waits for the one before it.
    for (final gate in gates.reversed) {
      gate.complete();
      await pumpEventQueue();
    }
    expect(await Future.wait(done), [0, 1, 2]);
    expect(said, [
      for (var i = 0; i < 3; i++) ...['$i starts', '$i ends'],
    ]);
  });

  test(
    'a step that fails answers with it, and the next has its turn',
    () async {
      final inTurn = TakeTurns();
      final first = inTurn<int>(() async => throw StateError('no'));
      final second = inTurn(() async => 2);
      await expectLater(first, throwsStateError);
      expect(await second, 2);
    },
  );

  test('one handed while none runs starts at once', () async {
    final inTurn = TakeTurns();
    await inTurn(() async {});
    var started = false;
    final done = inTurn(() async => started = true);
    expect(started, isTrue);
    await done;
  });

  test('reached without the code that opens files', () {
    // The browser preview builds with it, and has no dart:ffi.
    final source = File('lib/src/ledger_vault/take_turns.dart');
    expect(
      RegExp(
        "^(?:import|export) '(.*)'",
        multiLine: true,
      ).allMatches(source.readAsStringSync()).map((m) => m[1]),
      ['dart:async'],
    );
  });
}
