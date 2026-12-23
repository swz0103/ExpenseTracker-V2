import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/ledger_captures.dart';

import '../support/fake_book.dart';

void main() {
  test('nothing is heard of unless it is given, or booked by itself', () {
    const none = CaptureSources();
    expect((none.offered, none.booking.on), (false, false));
    void heard() => fail('it never changes');
    none.booking
      ..addListener(heard)
      ..turn(on: true)
      ..removeListener(heard);
    expect(none.booking.on, isFalse);
  });

  test('it is offered where either the notices or the mail are', () {
    for (final (notices, mail) in [(true, false), (false, true)]) {
      final sources = CaptureSources(
        notices: FakeAccess(offered: notices),
        mail: FakeMail(offered: mail),
      );
      expect(sources.offered, isTrue, reason: '$notices $mail');
    }
  });
}
