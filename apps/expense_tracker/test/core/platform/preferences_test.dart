import 'package:ledger_trade_costs/calc/charges.dart'
    show BrokerMinimums, highestMinimumFee;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:design/theme.dart';
import 'package:expense_tracker/src/core/diagnostics/error_log.dart';
import 'package:expense_tracker/src/core/platform/preferences.dart';
import 'package:expense_tracker/src/core/ledger/models/broker_settings.dart';
import 'package:expense_tracker/src/core/platform/preference_choices.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/saved_parts.dart';

/// What the whole app keeps of the person's choices (`Preferences`): the
/// look, the first-start tour, the phone's copy of the broker's terms; and
/// the choices' words. Each feature's part is tested beside it.
void main() {
  late Directory directory;
  late File former;
  setUp(() {
    directory = Directory.systemTemp.createTempSync('preferences-');
    former = File('${directory.path}/preferences.json');
  });
  tearDown(() => directory.deleteSync(recursive: true));

  File own() => File('${directory.path}/settings/app.json');

  /// The app's part kept in [directory], as the app opens it at its
  /// start. Whatever opening writes is written before it is used.
  Future<Preferences> open() async {
    final preferences = await keptIn(Preferences(), directory);
    await preferences.saved;
    return preferences;
  }

  test('a settings file that cannot be read or written is kept in the error '
      'log; the defaults and this run go on', () async {
    own()
      ..parent.createSync()
      ..writeAsStringSync('not json');
    var before = ErrorLog.instance.count;
    final read = await open();
    expect(read.appearance, Appearance.system);
    expect(ErrorLog.instance.count, before + 1);
    expect(ErrorLog.instance.entries.first.$2, startsWith('讀取設定：'));

    // Where its folder should be there is a file: nothing can be written.
    // The change is kept for this run, and the fault for 診斷.
    File('${directory.path}/blocked').writeAsStringSync('x');
    before = ErrorLog.instance.count;
    final unwritable = await keptIn(
      Preferences(),
      Directory('${directory.path}/blocked'),
    );
    unwritable.update(appearance: Appearance.dark);
    await unwritable.saved;
    expect(unwritable.appearance, Appearance.dark);
    expect(ErrorLog.instance.count, before + 1);
    expect(
      ErrorLog.instance.entries.first.$2,
      startsWith('儲存設定：FileSystemException: '),
    );
  });

  test('the look and the tour are kept in their file and read back', () async {
    final preferences = await open()
      ..update(
        appearance: Appearance.dark,
        vibration: Vibration.light,
        started: true,
      );
    await preferences.saved;
    final again = await open();
    expect(again.appearance, Appearance.dark);
    expect(again.vibration, Vibration.light);
    expect(again.started, isTrue);
    expect(jsonDecode(own().readAsStringSync()), {
      'appearance': 'dark',
      'vibration': 'light',
      'started': true,
      'brokerFromBook': false,
    });
  });

  test("D146: the broker's terms kept on the phone are read, held to "
      "range, never forgotten, and marked as the book's copy until an "
      'older app rewrites them (FIX-R53)', () async {
    expect((await open()).phoneBroker, isNull);
    former.writeAsStringSync(
      '{"brokerDiscount": 2800, "minimumFee": -5, '
      '"oddLotMinimumFee": ${highestMinimumFee + 1}}',
    );
    final preferences = await open();
    expect(
      preferences.phoneBroker,
      const BrokerSettings(
        discount: 2800,
        minimums: BrokerMinimums(boardLot: 0, oddLot: highestMinimumFee),
      ),
    );
    // Kept as read until the book takes them over.
    preferences.update(appearance: Appearance.dark);
    await preferences.saved;
    expect((await open()).phoneBroker?.discount, 2800);
    expect((await open()).brokerFromBook, isFalse);
    final again = await open();
    const book = BrokerSettings(discount: 3000);
    again.keepBrokerFromBook(book);
    await again.saved;
    expect((await open()).phoneBroker, book);
    expect((await open()).brokerFromBook, isTrue);
    final kept = jsonDecode(own().readAsStringSync()) as Map<String, Object?>;
    expect(kept['brokerDiscount'], 3000);
    // An older app keeps only the keys it knows, and so drops the mark;
    // what it wrote is the person's last change, and is taken.
    former.writeAsStringSync('{"brokerDiscount": 2000}');
    expect((await open()).brokerFromBook, isFalse);
    expect((await open()).phoneBroker?.discount, 2000);
    // One field alone is enough to bring over; the rest standard.
    former.writeAsStringSync('{"minimumFee": 10}');
    expect(
      (await open()).phoneBroker,
      const BrokerSettings(minimums: BrokerMinimums(boardLot: 10)),
    );
  });

  test('震動 kept as on or off before 0.20.0 reads as 標準 or 關', () async {
    former.writeAsStringSync('{"haptics":false}');
    expect((await open()).vibration, Vibration.off);
    former.writeAsStringSync('{"haptics":true}');
    expect((await open()).vibration, Vibration.standard);
    // Written again in the way of now.
    final changed = await open()
      ..update(vibration: Vibration.light);
    // Written before the next opening, whose start clears what a stop
    // part way left beside the files: a write still under way included.
    await changed.saved;
    expect((await open()).vibration, Vibration.light);
  });

  test('a broken file leaves the defaults', () async {
    own()
      ..parent.createSync()
      ..writeAsStringSync('{not json');
    final preferences = await open();
    expect(preferences.appearance, Appearance.system);
    expect(preferences.vibration, Vibration.standard);
  });

  test('a change tells only the part it is in', () {
    final preferences = Preferences();
    var look = 0;
    var start = 0;
    preferences.watch(const {PreferenceTopic.look}).addListener(() => look++);
    preferences.watch(const {PreferenceTopic.start}).addListener(() => start++);
    preferences.update(appearance: Appearance.system);
    expect((look, start), (0, 0), reason: 'nothing changed');
    preferences.update(appearance: Appearance.dark);
    preferences.update(started: true);
    preferences.keepBrokerFromBook(const BrokerSettings(discount: 3000));
    expect((look, start), (1, 1));
  });

  test('the auto-lock choices: their words and how long away locks', () {
    expect(
      [for (final a in AutoLock.values) (a.label, a.after)],
      const [
        ('立即', Duration.zero),
        ('1 分鐘', Duration(minutes: 1)),
        ('5 分鐘', Duration(minutes: 5)),
        ('15 分鐘', Duration(minutes: 15)),
        ('不自動上鎖', null),
      ],
    );
    expect(AutoLock.standard, AutoLock.fiveMinutes);
  });

  test('a trip the app itself started locks no sooner than five minutes, '
      'and a longer choice or never is left as it is', () {
    Duration? limit(AutoLock a, {required bool onErrand}) =>
        a.limit(onErrand: onErrand);
    expect(limit(AutoLock.immediately, onErrand: false), Duration.zero);
    expect(
      limit(AutoLock.immediately, onErrand: true),
      const Duration(minutes: 5),
    );
    expect(
      limit(AutoLock.oneMinute, onErrand: true),
      const Duration(minutes: 5),
    );
    expect(
      limit(AutoLock.oneMinute, onErrand: false),
      const Duration(minutes: 1),
    );
    expect(
      limit(AutoLock.fiveMinutes, onErrand: true),
      const Duration(minutes: 5),
    );
    expect(
      limit(AutoLock.fifteenMinutes, onErrand: true),
      const Duration(minutes: 15),
    );
    expect(limit(AutoLock.never, onErrand: true), isNull);
    expect(limit(AutoLock.never, onErrand: false), isNull);
  });

  test('the palette turns dark and back when painted', () {
    addTearDown(() => Shade.dark = false);
    const ink = AppColors.ink;
    expect(ink.toARGB32(), 0xFF26323A);
    Shade.dark = true;
    expect(ink.toARGB32(), 0xFFCDD4D7);
    expect(AppColors.paper.computeLuminance(), lessThan(0.05));
    expect(AppColors.onAccent.toARGB32(), 0xFF0F1A1F);
    Shade.dark = false;
    expect(AppColors.paper.computeLuminance(), greaterThan(0.8));
  });

  test('words read at 4.5:1 or more on every surface, light and dark', () {
    addTearDown(() => Shade.dark = false);
    double contrast(Color a, Color b) {
      final (x, y) = (a.computeLuminance(), b.computeLuminance());
      return (max(x, y) + 0.05) / (min(x, y) + 0.05);
    }

    const words = {
      'ink': AppColors.ink,
      'muted': AppColors.muted,
      'hint': AppColors.hint,
      'accent': AppColors.accent,
      'positive': AppColors.positive,
      'negative': AppColors.negative,
      'investment': AppColors.investment,
      'goldText': AppColors.goldText,
      'transfer': AppColors.transfer,
      'receivable': AppColors.receivable,
    };
    const surfaces = {
      'paper': AppColors.paper,
      'panel': AppColors.panel,
      'tile': AppColors.tile,
      'hero': AppColors.hero,
      'selected': AppColors.selected,
    };
    for (final dark in [false, true]) {
      Shade.dark = dark;
      for (final MapEntry(key: w, value: word) in words.entries) {
        for (final MapEntry(key: s, value: surface) in surfaces.entries) {
          expect(
            contrast(word, surface),
            greaterThanOrEqualTo(4.5),
            reason: '$w on $s, ${dark ? 'dark' : 'light'}',
          );
        }
      }
      for (final fill in [
        AppColors.accent,
        AppColors.positive,
        AppColors.negative,
      ]) {
        expect(contrast(AppColors.onAccent, fill), greaterThanOrEqualTo(4.5));
      }
    }
  });
}
