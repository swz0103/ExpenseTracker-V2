import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_recurring/src/feature/recurring_page.dart';
import 'package:ledger_entries/model/recurring.dart';

import 'fake_reads.dart';

// The pages' month: today 2026-10-20; rent booked on the 1st; Netflix (in
// US$, worth 480) and a magazine due on the 9th; a club let go on the
// 12th; an item with no rate yet; cable TV due today; the salary and the
// phone on the 25th; a paused gym.

Recurring _item(
  String id,
  String name,
  int amount,
  int day, {
  String account = 'bank',
  bool income = false,
  bool active = true,
  Set<DateTime> skipped = const {},
}) => Recurring(
  id: id,
  name: name,
  amount: amount,
  day: day,
  account: account,
  category: id,
  income: income,
  active: active,
  skipped: skipped,
  start: DateTime.utc(2026, 1, day),
);

// Today 2026-10-20.
final rent = _item('rent', '房租', 12000, 1);
final nf = _item('nf', 'Netflix', 15, 9, account: 'usd');
final mag = _item('mag', '雜誌', 100, 9);
final club = _item(
  'club',
  '社團',
  300,
  12,
  skipped: {DateTime.utc(2026, 10, 12)},
);
final yen = _item('yen', '日本會員', 1000, 15, account: 'usd');
final tv = _item('tv', '有線電視', 600, 20);
final pay = _item('pay', '薪水', 50000, 25, income: true);
final phone = _item('phone', '電話', 999, 25);
final gym = _item('gym', '健身房', 800, 3, active: false);

/// The book of every item above.
FakeBook planned() => FakeBook(
  [rent, nf, mag, club, yen, tv, pay, phone, gym],
  booked: {
    'rent': {
      DateTime.utc(2026, 10, 1): bookingOf(rent, DateTime.utc(2026, 10, 1)),
    },
  },
  worths: {'nf': 480},
  unrated: {'yen'},
);

/// 定期交易 on [given], else [planned].
Future<FakeBook> showMain(WidgetTester tester, [FakeBook? given]) async {
  final book = given ?? planned();
  await tester.pumpWidget(onPhone(RecurringPage(scope: book.scope())));
  return book;
}

/// Chooses [day] on the calendar.
Future<void> tapDay(WidgetTester tester, int day) async {
  await tester.tap(find.text('$day').first);
  await tester.pumpAndSettle();
}
