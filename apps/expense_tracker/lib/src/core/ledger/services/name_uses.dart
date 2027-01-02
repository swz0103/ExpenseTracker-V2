import '../models/models.dart';

/// How many entries and recurring items something in the book is on.
typedef NameUses = ({int entries, int recurring});

/// What merging or deleting the [category], [merchant] or [tag] of that
/// name changes: every one of a book's [entries] written on it, 預定 ones
/// too, and of its [recurring] items.
NameUses usesOf(
  Iterable<Entry> entries,
  Iterable<Recurring> recurring, {
  String? category,
  String? merchant,
  String? tag,
}) {
  bool on(Entry e) =>
      category != null &&
          (e.category == category ||
              e.fee > 0 &&
                  e.type == EntryType.transfer &&
                  e.feeUnder == category ||
              e.parts.any((part) => part.$1 == category)) ||
      merchant != null && e.merchant == merchant ||
      tag != null && e.tags.contains(tag);
  return (
    entries: entries.where(on).length,
    recurring: recurring
        .where(
          (item) =>
              category != null && item.category == category ||
              merchant != null && item.merchant == merchant,
        )
        .length,
  );
}
