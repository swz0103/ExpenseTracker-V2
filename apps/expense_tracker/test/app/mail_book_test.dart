import 'package:expense_tracker/src/app/capture_intake.dart';
import 'package:expense_tracker/src/app/mail_book.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/captures/model/capture_settings.dart';
import 'package:expense_tracker/src/features/captures/model/mail_box.dart';
import 'package:expense_tracker/src/features/captures/model/mail_feed.dart';
import 'package:expense_tracker/src/features/captures/model/mail_settings.dart';
import 'package:flutter_test/flutter_test.dart';

import '../baseline/baseline_ledger.dart';
import '../support/gmail.dart';

/// The mails of the person's Gmail as they come into the book, with
/// 刷卡自動入帳 on: only what is the bank's own is booked by itself.
void main() {
  late Ledger ledger;

  setUp(() {
    ledger = Ledger(
      today: day(2026, 12, 21),
      accounts: const [
        Account('cube', '日常卡', AccountKind.card, 0, lastFour: '1234'),
      ],
      categories: starterCategories(),
      entries: [
        Entry(
          id: 'before',
          date: day(2026, 12, 1),
          type: EntryType.expense,
          amount: 60,
          account: 'cube',
          category: starterFood,
          merchant: '早餐店',
        ),
      ],
      holdings: const [],
      budgets: const [],
      recurring: const [],
    );
  });

  /// Reads [mails], and returns how many were booked by themselves.
  Future<int> read(Map<String, Object?> mails) async {
    var booked = 0;
    final intake = CaptureIntake(CaptureSettings())..turn(on: true);
    final feed = MailFeed(
      MailSettings(),
      MailBox(
        FakeGmail(mails),
        token: ({required interactive}) async => 'token',
        forget: (_) async {},
        revoke: (_) async {},
      ),
      book: () => mailBookOf(ledger, intake.take),
      told: (self) => booked += self.count,
      leaveShared: () => false,
      clock: () => DateTime.utc(2026, 12, 21, 9),
    );
    addTearDown(feed.dispose);
    await feed.connect();
    expect(feed.problem, isNull);
    return booked;
  }

  List<(int, bool)> waiting() => [
    for (final c in ledger.captures.waiting) (c.amount, c.unverified),
  ];

  const bank = 'service@pxbillrc01.cathaybk.com.tw';

  test("the bank's own is booked at once", () async {
    final mail = cathayMail([('16:19', 160)], from: bank, shop: '早餐店');
    expect(await read({'m': mail}), 1);
    expect(ledger.entries.byId('capture-m.0')?.amount, 160);
    expect(waiting(), isEmpty);
  });

  test('one not proven to be from it waits, and says so', () async {
    for (final (i, over) in [
      <Map<String, String>>[],
      [provenFrom('pxbillrc01.cathaybk.com.tw', found: 'fail')],
      [provenFrom('example.com')],
    ].indexed) {
      final mail = cathayMail(
        [('16:19', 160 + i)],
        from: bank,
        shop: '早餐店',
        over: over,
      );
      expect(await read({'m$i': mail}), 0, reason: '$over');
      expect(waiting(), contains((160 + i, true)));
    }
    expect(ledger.entries.all, hasLength(1));
  });

  test("one that only has the bank's address in its name is not its", () async {
    for (final from in [
      '"某銀行 <$bank>" <a@example.com>',
      '某銀行 <$bank> <a@example.com>',
    ]) {
      final mail = cathayMail(
        [('16:19', 160)],
        from: from,
        shop: '早餐店',
        over: [provenFrom('example.com')],
      );
      expect(await read({'m': mail}), 0, reason: from);
      expect(ledger.captures.all, isEmpty);
    }
    expect(ledger.entries.all, hasLength(1));
  });
}
