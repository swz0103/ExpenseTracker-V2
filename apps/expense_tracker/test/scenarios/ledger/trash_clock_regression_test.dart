import 'package:core/constants/retention.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/trash_world.dart';

const _minute = Duration(minutes: 1);
const _hour = Duration(hours: 1);
const _day = Duration(days: 1);

/// Every way the trash was found to let go early (130, 134,
/// 137), each played on a [TrashWorld] as the review played it: the
/// entry is kept where it was let go before, and goes once its 30 days
/// passed for real.
void main() {
  group('the clock set back or on', () {
    test('A: the clock set back 100 days for three days, an entry '
        'deleted, the phone started again, the clock walked on 3 days an '
        'hour', () {
      final w = _settled(200);
      w.offset = -_day * 100;
      for (var k = 0; k < 3; k++) {
        w
          ..wait(_hour)
          ..kill()
          ..open()
          ..offset += _day;
      }
      final x = w.delete();
      w.reboot();
      while (w.offset < Duration.zero) {
        w
          ..offset += _day * 3
          ..wait(_hour)
          ..back();
      }
      w
        ..offset = Duration.zero
        ..wait(_day)
        ..back();
      expect(w.keeps(x), isTrue);
      _goesInTime(w, x);
    });

    test('B: the phone not telling its uptime, the clock a year on, '
        'two days more, the app started again between', () {
      final w = _settled(40);
      w
        ..reboot(told: false)
        ..open()
        ..wait(_hour * 2);
      final y = w.delete();
      for (final on in [365, 366, 367]) {
        w
          ..offset = _day * on
          ..kill()
          ..open();
      }
      expect(w.keeps(y), isTrue);
      w.offset = Duration.zero;
      _goesInTime(w, y);
    });

    test('C: the clock set a year on by mistake and left, the app '
        'opened once a day', () {
      final w = _settled(60)..wait(_hour);
      final z = w.delete();
      w.offset = _day * 365;
      for (var d = 1; d < 30; d++) {
        w
          ..wait(_day)
          ..kill()
          ..open();
        expect(w.keeps(z), isTrue, reason: 'day $d');
      }
      w
        ..wait(_day)
        ..kill()
        ..open();
      expect(w.keeps(z), isFalse, reason: 'the uptime tells 30 days');
      expect(w.early, isEmpty);
    });

    test('D: opened in the morning, an entry deleted at night, the clock '
        'set 36 to 39 days on an hour apart, the app returned to', () {
      final w = _settled(60)..wait(_hour * 12);
      final entry = w.delete();
      for (final on in [36, 37, 38, 39]) {
        w
          ..offset = _day * on
          ..back()
          ..wait(_hour);
      }
      expect(w.keeps(entry), isTrue);
      w.offset = Duration.zero;
      _goesInTime(w, entry);
    });

    test('E: the phone started again once, then a year on, and on, an '
        'hour apart', () {
      final w = _settled(60);
      final v = w.delete();
      w
        ..reboot()
        ..open();
      for (final on in [365, 366, 367]) {
        w
          ..offset = _day * on
          ..back()
          ..wait(_hour);
      }
      expect(w.keeps(v), isTrue);
      w.offset = Duration.zero;
      _goesInTime(w, v);
    });

    test('F: a backup just restored (or a book from a version before the '
        'count), then a year on, and on, an hour apart', () {
      final w = _settled(60);
      final r = w.delete();
      w.restore();
      for (final on in [365, 366, 367]) {
        w
          ..offset = _day * on
          ..back()
          ..wait(_hour);
      }
      expect(w.keeps(r), isTrue);
      w.offset = Duration.zero;
      _goesInTime(w, r);
    });

    test('F: a book from a version before the count keeps what its trash '
        'holds its whole 30 days, from the upgrade', () {
      final w = TrashWorld(legacy: true)..open();
      for (final on in [365, 366, 367]) {
        w
          ..offset = _day * on
          ..back()
          ..wait(_hour);
      }
      expect(w.keeps('old1'), isTrue);
      w.offset = Duration.zero;
      _goesInTime(w, 'old1');
    });
  });

  group('a phone started again', () {
    for (final (name, step, times) in [
      ('A: 3 days on, ten times', 3, 10),
      ('B: a year on, then a day more, twice', 365, 3),
      ('C: a day on, twelve times', 1, 12),
    ]) {
      test('$name, unlocked again each time within minutes', () {
        final w = _settled(39);
        final x = w.delete();
        for (var i = 1; i <= times; i++) {
          w
            ..offset = _day * (step == 365 ? 364 + i : step * i)
            ..wait(_minute * 2)
            ..open();
        }
        expect(w.keeps(x), isTrue);
        w.offset = Duration.zero;
        _goesInTime(w, x);
      });
    }

    test('D: a book just restored, unlocked three times a year on', () {
      final w = _settled(39);
      final x = w.delete();
      w.restore();
      for (final on in [365, 366, 367]) {
        w
          ..offset = _day * on
          ..wait(_minute * 2)
          ..open();
      }
      expect(w.keeps(x), isTrue);
      w.offset = Duration.zero;
      _goesInTime(w, x);
    });

    test('the clock set back, an entry deleted, the clock put right '
        'a step at a time across starts of the app', () {
      final w = _settled(200);
      w.offset = -_day * 100;
      final x = w.delete();
      while (w.offset < Duration.zero) {
        w
          ..offset += _day * 3
          ..wait(_minute * 5)
          ..kill()
          ..open();
      }
      expect(w.keeps(x), isTrue);
      w.offset = Duration.zero;
      _goesInTime(w, x);
    });

    test('a write refused, the book read back: the count goes on, '
        'never from what was kept before', () {
      final w = _settled(10);
      final x = w.delete();
      w
        ..wait(_hour)
        ..refuse = 2
        ..delete()
        ..offset = _day * 365
        ..open();
      expect(w.keeps(x), isTrue);
      w.offset = Duration.zero;
      _goesInTime(w, x);
    });
  });

  group('a clock set back', () {
    test('the clock flipping between a year on and right five times '
        'one evening, in one run and across starts of the app', () {
      final w = _settled(40);
      final y = w.delete();
      for (final on in [365, 0, 365, 0, 365]) {
        w
          ..offset = _day * on
          ..back();
      }
      for (final on in [365, 0, 365, 0, 365]) {
        w
          ..offset = _day * on
          ..kill()
          ..open();
      }
      expect(w.keeps(y), isTrue);
      w.offset = Duration.zero;
      _goesInTime(w, y);
    });

    test('the clock lost 100 days, an entry deleted with it right, '
        'then set back again', () {
      final w = _settled(10)..offset = -_day * 100;
      for (var d = 0; d < 100; d++) {
        w
          ..wait(_day)
          ..kill()
          ..open();
      }
      w.offset = Duration.zero;
      final x = w.delete();
      w.offset = -_day * 99;
      for (var d = 0; d < 5; d++) {
        w
          ..wait(_day)
          ..kill()
          ..open();
      }
      w.offset = Duration.zero;
      _goesInTime(w, x);
    });

    test('the clock set on a few days at a time within minutes', () {
      final w = _settled(40);
      final x = w.delete();
      for (var i = 1; i <= 20; i++) {
        w
          ..offset = _day * 3 * i
          ..wait(_minute)
          ..back();
      }
      expect(w.keeps(x), isTrue);
      w.offset = Duration.zero;
      _goesInTime(w, x);
    });
  });

  group('the trash by its own clock', () {
    test('the clock set back two months and put right: what was in '
        'the trash stays its 30 days', () {
      final w = _settled(10);
      final x = w.delete();
      w
        ..kill()
        ..offset = -_day * 60
        ..open()
        ..kill()
        ..offset = Duration.zero;
      _goesInTime(w, x);
    });

    test('opened once a week, the trash still empties', () {
      final w = _settled(10);
      final x = w.delete();
      for (var week = 1; week <= 5; week++) {
        w
          ..wait(_day * 7)
          ..kill()
          ..open();
      }
      expect(w.keeps(x), isFalse);
      expect(w.early, isEmpty);
    });
  });

  test('a backup restored: what its trash holds goes 30 days after the '
      'restore, not after the count the book it came from had', () {
    final w = _settled(400);
    final x = w.delete();
    w.restore();
    _goesInTime(w, x);
  });
}

/// A world [days] days in, the clock right, the app opened each morning.
TrashWorld _settled(int days) {
  final w = TrashWorld()..open();
  for (var d = 0; d < days; d++) {
    w
      ..wait(_day)
      ..kill()
      ..open();
  }
  return w;
}

/// The clock right, the app opened each morning: [id] is let go within
/// 32 days, and never early.
void _goesInTime(TrashWorld w, String id) {
  final start = w.real;
  while (w.keeps(id) && w.real - start <= trashRetention + _day * 2) {
    w
      ..wait(_day)
      ..kill()
      ..open();
  }
  expect(w.keeps(id), isFalse);
  expect(w.early, isEmpty);
}
