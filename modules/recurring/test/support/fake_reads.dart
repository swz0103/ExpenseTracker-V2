import 'package:ledger_entries/model.dart';
import 'package:ledger_recurring/model/recurring.dart';
import 'package:ledger_recurring/model/recurring_reads.dart';

/// The recurring reads of a few lists: [items], the [booked] entry of
/// each item's days by its id, and the NT$ an item is worth by its id
/// ([worths]; its amount when not named, nothing when [unrated] names
/// it).
class FakeReads implements RecurringReads {
  FakeReads(
    this.items, {
    this.booked = const {},
    this.worths = const {},
    this.unrated = const {},
  });

  @override
  List<Recurring> items;

  final Map<String, Map<DateTime, Entry>> booked;
  final Map<String, int> worths;
  final Set<String> unrated;

  @override
  Map<DateTime, Entry> bookedDays(Recurring item) => booked[item.id] ?? {};

  @override
  bool rated(Recurring item) => !unrated.contains(item.id);

  @override
  int worth(Recurring item) => rated(item) ? worths[item.id] ?? item.amount : 0;
}

/// The entry that booked [item] on [day].
Entry bookingOf(Recurring item, DateTime day) => Entry(
  id: '${item.id}-${day.month}-${day.day}',
  date: day,
  type: item.income ? EntryType.income : EntryType.expense,
  amount: item.amount,
  account: item.account,
  category: item.category,
  recurring: item.id,
);
