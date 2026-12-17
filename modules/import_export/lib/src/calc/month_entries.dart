import 'package:ledger_entries/model.dart' show Entry;

/// A month's entries, every one written, as the book keeps them: what a
/// duplicate check looks at (`EntryReader.inMonth` in the app).
typedef MonthEntries = Iterable<Entry> Function(int year, int month);
