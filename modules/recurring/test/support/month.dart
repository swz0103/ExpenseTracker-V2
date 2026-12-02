import 'package:ledger_recurring/model/recurring.dart';

import 'fake_reads.dart';

// A month of items for the calc's tests: today 2026-10-20, rent booked on
// the 1st, Netflix in US$ worth 480, the salary, an item with no rate yet,
// a yearly insurance, a paused gym and a magazine let go on 10/3.

final today = DateTime.utc(2026, 10, 20);
final rent = Recurring(
  id: 'rent',
  name: '房租',
  amount: 12000,
  day: 1,
  account: 'bank',
  category: 'home',
  start: DateTime.utc(2026, 1, 1),
);
final netflix = Recurring(
  id: 'nf',
  name: 'Netflix',
  amount: 15,
  day: 25,
  account: 'usd',
  category: 'fun',
  start: DateTime.utc(2026, 1, 25),
);
final pay = Recurring(
  id: 'pay',
  name: '薪水',
  amount: 50000,
  day: 25,
  income: true,
  account: 'bank',
  category: 'pay',
  start: DateTime.utc(2026, 1, 25),
);
final yen = Recurring(
  id: 'yen',
  name: '日本會員',
  amount: 1000,
  day: 9,
  account: 'jpy',
  category: 'fun',
  start: DateTime.utc(2026, 1, 9),
);
final insurance = Recurring(
  id: 'ins',
  name: '保險',
  amount: 6000,
  day: 1,
  unit: RepeatUnit.year,
  account: 'bank',
  category: 'ins',
  start: DateTime.utc(2025, 3, 1),
);
final paused = Recurring(
  id: 'gym',
  name: '健身房',
  amount: 999,
  day: 3,
  account: 'bank',
  category: 'fun',
  active: false,
  start: DateTime.utc(2026, 1, 3),
);
final skipping = Recurring(
  id: 'skip',
  name: '雜誌',
  amount: 100,
  day: 3,
  account: 'bank',
  category: 'fun',
  start: DateTime.utc(2026, 1, 3),
  skipped: {DateTime.utc(2026, 10, 3)},
);

/// The book of every item above.
FakeReads reads() => FakeReads(
  [rent, netflix, pay, yen, insurance, paused, skipping],
  booked: {
    'rent': {DateTime.utc(2026, 10, 1): bookingOf(rent, today)},
  },
  // US$15.00 at 32.
  worths: {'nf': 480},
  unrated: {'yen'},
);
