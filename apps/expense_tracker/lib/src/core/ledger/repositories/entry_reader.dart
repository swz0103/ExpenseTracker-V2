import '../models/models.dart';

/// What the screens and queries may ask of the entries: no way to change
/// them.
///
/// The trades of 過往投資 (`PastInvestment.isPast`) are entries of the book,
/// in [all], [ofAccount] and [ofHolding], and no records of it: [inMonth],
/// [onDay], [newestMonths] and [firstDate], which the lists, the sums and
/// the search read, do not have them.
abstract interface class EntryReader {
  /// Every entry in the order written; the list cannot be changed. An
  /// entry brought back from the trash or by an undo is back in its own
  /// place, so this order is the entries' history, whatever was
  /// done since.
  List<Entry> get all;

  /// Where the entry [id] stands in the order written: its place, kept
  /// while it is in the trash. Every tie between entries of a day is
  /// broken by it, never by where an entry happens to be held.
  int orderOf(String id);

  int get length;

  bool get isEmpty;

  /// The entry with [id], if it is still in the book.
  Entry? byId(String id);

  /// Entries in [year]/[month], newest day first; within a day the most
  /// recently recorded first. The list cannot be changed.
  List<Entry> inMonth(int year, int month);

  /// Entries on [day], in [inMonth] order.
  List<Entry> onDay(DateTime day);

  /// Each month's entries in [inMonth] order, the newest month first:
  /// every entry newest first, a month at a time.
  Iterable<List<Entry>> get newestMonths;

  /// The entries paid from or into [account], the oldest day first and
  /// within a day in the order written. The list cannot be changed.
  List<Entry> ofAccount(String account);

  /// The entries booking the recurring item [id], in [ofAccount] order
  /// (a booking written ahead, 預定, among them). The list cannot be
  /// changed, and the same list is handed out until a booking of [id]
  /// changes.
  List<Entry> ofRecurring(String id);

  /// The entries written as one under [group], in the order written. The
  /// list cannot be changed.
  List<Entry> inGroup(String group);

  /// The entries of the stock [code] (its trades and dividends), in the
  /// order written. The list cannot be changed, and the same list is
  /// handed out until an entry of [code] changes.
  List<Entry> ofHolding(String code);

  /// Every stock an entry names ([ofHolding]); one whose entries are all
  /// gone may still be among them, with none.
  Iterable<String> get holdingCodes;

  /// [some] of the entries in the order they were written.
  List<Entry> written(Iterable<Entry> some);

  /// The day of the first entry; null when there is none.
  DateTime? get firstDate;

  /// How much of the entry with [id] has been refunded by entries that
  /// refund it.
  int refundedTotal(String id);

  /// The entries that refund the entry with [id].
  List<Entry> refundsOf(String id);

  /// A number that changes whenever an entry paid from or into [account]
  /// is added, taken away or changed, and whenever the book changes in a
  /// way not followed entry by entry: what was worked out for [account]
  /// alone still holds while it stays the same.
  int versionOf(String account);

  /// The entries of [account] added and taken away since its
  /// [versionOf] was [since], in the order it happened (a change in
  /// place is the old entry taken away, then the new one added): what a
  /// figure kept for [account] alone is brought up to date by. Null when
  /// they were not followed one by one (the book changed in a way not
  /// followed entry by entry, or too many changes ago), so the figure is
  /// worked out again.
  List<EntryChange>? changesOf(String account, int since);

  /// A number that changes whenever an entry naming a stock is added,
  /// taken away or changed, and whenever the book changes in a way not
  /// followed entry by entry.
  int get holdingsVersion;

  /// The stocks an entry of which was added, taken away or changed since
  /// [holdingsVersion] was [since]: those whose holdings a replay must
  /// work out again. Null when the book changed in a way not followed
  /// entry by entry since.
  Set<String>? holdingsChangedSince(int since);
}

/// An entry added to the book or taken away from it
/// ([EntryReader.changesOf]).
typedef EntryChange = ({Entry entry, bool added});

/// The order every list of entries is shown in, newest first: by day,
/// then the later written first, as [EntryReader.orderOf] keeps it.
/// The one tie-break, whatever the entries' place in memory.
Comparator<Entry> newestFirst(EntryReader book) => (a, b) {
  final byDay = b.date.compareTo(a.date);
  return byDay != 0 ? byDay : book.orderOf(b.id).compareTo(book.orderOf(a.id));
};
