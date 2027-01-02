import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:expense_tracker/src/app/saved_choices.dart';
import 'package:expense_tracker/src/core/formatting/json_fields.dart';
import 'package:expense_tracker/src/core/platform/memory_keystore.dart';
import 'package:expense_tracker/src/core/platform/saved_state.dart';
import 'package:expense_tracker/src/core/platform/state_files.dart';
import 'package:flutter_test/flutter_test.dart';

/// Every part of the saved choices spells each of its keys the same way
/// where it lists, reads and writes it, and has one default for each:
/// a key misspelt in one of those places, or a default written two ways,
/// would reset a choice after a restart without a word.
void main() {
  late Directory directory;
  setUp(() => directory = Directory.systemTemp.createTempSync('parts-'));
  tearDown(() => directory.deleteSync(recursive: true));

  /// Every part, as the app keeps them.
  List<SavedState<Enum>> parts() {
    final choices = SavedChoices();
    return [
      choices.app,
      choices.lock,
      choices.reminders,
      choices.backup,
      choices.overview,
      choices.updates,
      choices.accounts,
      choices.lottery,
      choices.holidays,
      choices.boardAsked,
      choices.rates,
      choices.mail,
      choices.captures,
    ];
  }

  /// What [state] keeps now, as its files would write it, kept in a
  /// folder of its own under [directory] that has no file yet (so
  /// nothing is read).
  Future<KeptState Function()> keptOf(SavedState<Enum> state) async {
    late KeptState Function() kept;
    final folder = directory.createTempSync(state.part.name);
    await state.keepIn((k) {
      kept = k;
      return StateFiles(folder, state.part, MemoryKeystore.instance, k);
    });
    return kept;
  }

  test('the parts checked are every part the app keeps', () {
    expect([for (final p in parts()) p.part], SavedChoices.parts);
  });

  test('each part writes only the keys it lists', () async {
    for (final state in parts()) {
      final kept = (await keptOf(state))();
      expect(
        state.part.keys,
        containsAll(kept.plain.keys),
        reason: state.part.name,
      );
      expect(
        state.part.privateKeys,
        containsAll(kept.private.keys),
        reason: state.part.name,
      );
    }
  });

  test('each part reads every key it lists', () {
    for (final state in parts()) {
      final plain = _Reads();
      final private = _Reads();
      state.keepInMemory(JsonFields(plain), JsonFields(private));
      final read = {...plain.read, ...private.read};
      expect(read, containsAll(state.part.keys), reason: state.part.name);
      expect(
        read,
        containsAll(state.part.privateKeys),
        reason: state.part.name,
      );
    }
  });

  test('a file with none of its keys reads as the defaults', () async {
    final fresh = parts();
    final empty = parts();
    for (final (i, state) in empty.indexed) {
      state.keepInMemory(const JsonFields({}), const JsonFields({}));
      final before = (await keptOf(fresh[i]))();
      final after = (await keptOf(state))();
      expect(
        jsonEncode(after.plain),
        jsonEncode(before.plain),
        reason: state.part.name,
      );
      expect(
        jsonEncode(after.private),
        jsonEncode(before.private),
        reason: state.part.name,
      );
    }
  });
}

/// A JSON object with no fields that notes each key asked of it.
final class _Reads extends MapBase<String, Object?> {
  final read = <String>{};

  @override
  Object? operator [](Object? key) {
    if (key is String) read.add(key);
    return null;
  }

  @override
  bool containsKey(Object? key) {
    if (key is String) read.add(key);
    return false;
  }

  @override
  void operator []=(String key, Object? value) {}

  @override
  void clear() {}

  @override
  Iterable<String> get keys => const [];

  @override
  Object? remove(Object? key) => null;
}
