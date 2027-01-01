import 'dart:io';

import 'package:expense_tracker/src/app/ledger_rates.dart';
import 'package:expense_tracker/src/core/messages/rate_messages.dart';
import 'package:expense_tracker/src/features/rates/model/rate_feed.dart';
import 'package:expense_tracker/src/features/rates/model/rates_kept.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_rates/ledger_rates.dart';

import '../support/rates.dart';

/// 匯率 reads the rates kept on this phone, and their download.
void main() {
  final today = DateTime.utc(2026, 12, 25);

  test(
    'a page hears of the download as it goes, and of what is chosen',
    () async {
      final port = FakeRatePort([today]);
      final feed = RateFeed(RatesKept(), port: port, today: () => today);
      addTearDown(feed.dispose);
      final book = LedgerRates(feed);
      final heard = <(bool, bool)>[];
      book.changes.addListener(
        () => heard.add((book.fetching, book.days.isEmpty)),
      );
      expect(book.canFetch, isTrue);
      await book.fetch();
      expect(heard.first, (true, true));
      expect(heard.last, (false, false));
      expect(book.problem, isNull);

      port
        ..error = const SocketException('no network')
        ..nowError = const SocketException('no network');
      await book.fetch(force: true);
      expect(book.problem, RateMessages.kept);
      port.error = null;
      expect((await book.yearOf('JPY'))?.last, 0.2);

      heard.clear();
      book.show(['USD', 'JPY']);
      book.ask(const Exchange(code: 'JPY', back: true));
      expect(heard, hasLength(2));
      expect(book.shown, ['USD', 'JPY']);
      expect(book.asked, feed.kept.asked);
    },
  );
}
