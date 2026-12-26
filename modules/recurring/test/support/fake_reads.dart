import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_entries/rules.dart' show RecordIssue;
import 'package:ledger_recurring/src/feature/recurring_looks.dart';
import 'package:ledger_entries/model/recurring.dart';
import 'package:ledger_recurring/src/model/recurring_reads.dart';
import 'package:shell/book.dart';

/// The recurring reads of a few lists: [items], the [booked] entry of
/// each item's days by its id, and the NT$ an item is worth by its id
/// ([worths]; its amount when not named, nothing when [unrated] names
/// it).
class FakeReads implements RecurringReads {
  FakeReads(
    this.items, {
    Map<String, Map<DateTime, Entry>>? booked,
    this.worths = const {},
    this.unrated = const {},
    this.opens = const {},
  }) : booked = booked ?? {};

  @override
  List<Recurring> items;

  final Map<String, Map<DateTime, Entry>> booked;
  final Map<String, int> worths;
  final Set<String> unrated;

  /// The first open month of each item by its id; asked for from always
  /// when not named.
  final Map<String, DateTime> opens;

  @override
  DateTime firstOpen(Recurring item) => opens[item.id] ?? DateTime.utc(1);

  @override
  Map<DateTime, Entry> bookedDays(Recurring item) => booked[item.id] ?? {};

  /// The entries written by hand that stand for a day, by item.
  final Map<String, Map<DateTime, Entry>> hand = {};

  @override
  Entry? byHand(Recurring item, DateTime day) => hand[item.id]?[day];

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

/// A book of a few recurring items as a module's page reads and changes
/// it, with what the pages asked of it noted: the book ([BookView]), the
/// frame ([ShellNav]), the recurring reads and changes ([RecurringBook])
/// and what the app draws ([looks]). Today is 2026-10-20.
final class FakeBook extends FakeReads
    implements BookView, BookEdits, ShellNav, RecurringBook {
  FakeBook(
    super.items, {
    super.booked,
    super.worths,
    super.unrated,
    super.opens,
    this.hidden = false,
    this.refuse = false,
    DateTime? today,
  }) : today = today ?? DateTime.utc(2026, 10, 20);

  bool hidden;

  /// Whether the book refuses the changes asked of it.
  bool refuse;

  @override
  final DateTime today;

  final changes = ChangeNotifier();

  /// What the pages asked for, in order.
  final asked = <String>[];

  /// The topics the pages last followed.
  Set<BookTopic> watched = {};

  @override
  Listenable watch(Set<BookTopic> topics) {
    watched = topics;
    return changes;
  }

  @override
  bool get amountsHidden => hidden;

  // The recurring reads besides the sums.
  @override
  DateTime? nextDate(Recurring item) =>
      _waiting(item) ??
      item
          .datesFrom(today, count: 2)
          .where(
            (d) => !item.skipped.contains(d) && bookedDays(item)[d] == null,
          )
          .firstOrNull;

  /// The first day of [item] come and not booked, from its first open
  /// month ([opens]) on; from this month on when that is not named.
  DateTime? _waiting(Recurring item) => !item.active
      ? null
      : item
            .datesFrom(
              opens[item.id] ?? DateTime.utc(today.year, today.month),
              count: 24,
            )
            .where(
              (d) =>
                  !d.isAfter(today) &&
                  !item.skipped.contains(d) &&
                  bookedDays(item)[d] == null,
            )
            .firstOrNull;

  @override
  List<Recurring> get due => [
    for (final r in items)
      if (_waiting(r) != null) r,
  ];

  @override
  List<Recurring> get upcoming => [
    for (final r in items)
      if (r.active && !due.contains(r)) r,
  ];

  @override
  Entry booking(Recurring item, {DateTime? day}) =>
      bookingOf(item, day ?? today);

  @override
  ({String name, String currency}) accountOf(String id) => switch (id) {
    'usd' => (name: '美元', currency: 'USD'),
    _ => (name: '銀行', currency: 'TWD'),
  };

  @override
  String iconOf(String id) => id;

  void _change(String what, Recurring item, List<Recurring> Function() to) {
    asked.add(what);
    if (refuse) throw StateError('refused');
    items = to();
    changes.notifyListeners();
  }

  @override
  void skip(Recurring item, DateTime day) => _change(
    'skip ${item.id} ${day.day}',
    item,
    () => [
      for (final r in items)
        r.id == item.id ? r.copyWith(skipped: {...r.skipped, day}) : r,
    ],
  );

  @override
  void unskip(Recurring item, DateTime day) => _change(
    'unskip ${item.id} ${day.day}',
    item,
    () => [
      for (final r in items)
        r.id == item.id ? r.copyWith(skipped: {...r.skipped}..remove(day)) : r,
    ],
  );

  @override
  void resume(Recurring item) => _change(
    'resume ${item.id}',
    item,
    () => [
      for (final r in items) r.id == item.id ? r.copyWith(active: true) : r,
    ],
  );

  /// What the app draws and does for the pages: every category's glyph is
  /// one, a refusal is noted, the form is noted.
  late final looks = RecurringLooks(
    glyphOf: (icon) => Glyph.other,
    refusalShown: (context, command) {
      try {
        command();
        return true;
      } on StateError {
        asked.add('refused');
        return false;
      }
    },
    edit: (context, book, {item}) async => asked.add('edit ${item?.id}'),
  );

  /// The page as the module's pages are given it.
  PageContext page() => PageContext(book: this, edits: this, nav: this);

  /// The page, this book and its looks, as the module's install makes
  /// them.
  RecurringScope scope() => RecurringScope(page(), this, looks);

  // The rest of the book, which the pages do not read.
  @override
  List<BookAccount> openAccounts(AccountKind kind) => const [];

  @override
  bool contains(String id) => true;

  @override
  BookAccount account(String id) => throw UnimplementedError();

  @override
  int balance(String id) => 0;

  @override
  int finalBalance(String id) => 0;

  @override
  int worthOf(String account) => 0;

  @override
  List<Entry> entriesOf(String id) => const [];

  @override
  int effect(Entry entry, String id) => entry.amount;

  @override
  Entry groupLead(Entry entry) => entry;

  @override
  TransferDrafts get transferDrafts =>
      TransferDrafts(main: 'bank', today: today);

  @override
  void rename(String id, String name) {}

  @override
  bool usedOutsideTrash(String id) => false;

  @override
  int trashedNaming(String id) => 0;

  @override
  void discardTrashedNaming(String id) {}

  @override
  VoidCallback? removeAccount(String id) => null;

  @override
  String explain(RecordIssue issue) => '';

  @override
  Future<bool> settleAndArchive(
    BuildContext context,
    String id,
    int left,
  ) async => false;

  @override
  VoidCallback? unarchive(String id) => throw UnimplementedError();

  @override
  Future<void> addLoan(BuildContext context) async {}

  @override
  Future<bool> editLoan(BuildContext context, String id) async => false;

  @override
  Future<void> reconcile(BuildContext context, String id) async {}

  // The frame.
  @override
  void back() => asked.add('back');

  @override
  void open(PageKey page, {String? id}) => asked.add('open ${page.value}');

  @override
  Future<void> compose({required EntryType type, Entry? draft}) async =>
      asked.add('compose ${type.name} ${draft?.id}');

  @override
  void showEntry(Entry entry) => asked.add('show ${entry.id}');

  @override
  Future<bool> Function(String name, List<int> bytes)? get saveFile => null;
}

/// A view tall and wide enough for a page's every row, in the test's
/// font, whose letters are wider than the app's.
void big(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// [child] in the app's theme.
Widget onPhone(Widget child) => MaterialApp(
  theme: appTheme(),
  home: Scaffold(body: child),
);
