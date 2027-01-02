import 'package:core/foundation_values.dart'
    show BusinessDate, BusinessDayAnswer, taiwanHolidays;
import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:domain/credit_cards.dart';
import 'package:flutter/material.dart';
import 'package:ledger_accounts/billing.dart';
import 'package:ledger_accounts/model.dart' show Account, Category;
import 'package:ledger_cards/src/feature/cards_looks.dart';
import 'package:ledger_cards/src/model/card_book.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_entries/rules.dart' show RecordIssue;
import 'package:shell/book.dart';

/// The day the card is looked at: the statement 9/21–10/20 closed, due
/// on 11/5.
final today = DateTime.utc(2026, 10, 25);

/// A policy of fixed answers: statements close on the 20th, due on the
/// 5th of the month after.
final class FixedBilling implements BillingPolicy {
  const FixedBilling();

  @override
  BillingDays billingDays(Account card, {DateTime? close}) =>
      (closing: 20, due: 5);

  @override
  (DateTime, DateTime, DateTime) statementOf(Account card, DateTime day) =>
      day.isAfter(DateTime.utc(2026, 10, 20))
      ? (
          DateTime.utc(2026, 10, 21),
          DateTime.utc(2026, 11, 20),
          DateTime.utc(2026, 12, 5),
        )
      : (
          DateTime.utc(2026, 9, 21),
          DateTime.utc(2026, 10, 20),
          DateTime.utc(2026, 11, 5),
        );

  @override
  (DateTime, DateTime, DateTime) closedBy(Account card, DateTime day) =>
      statementOf(card, DateTime.utc(2026, 10, 20));

  @override
  int billedPeriods(Account card, Entry e, DateTime at) => 1;
}

/// A policy by the card's own days on the real schedule
/// ([CardSchedule]): month ends, short months and leap years as the app
/// bills them, where [FixedBilling] answers 2026's dates only.
final class ScheduleOfDays implements BillingPolicy {
  const ScheduleOfDays();

  static CardSchedule _of(Account card) => CardSchedule(
    closingDay: card.closingDay ?? CardSchedule.defaultClosingDay,
    dueDay: card.dueDay ?? CardSchedule.defaultDueDay,
  );

  static (DateTime, DateTime, DateTime) _dates(CardCycle cycle) => (
    cycle.startsAfter.addDays(1).asUtcMidnight,
    cycle.closesOn.asUtcMidnight,
    cycle.dueOn.asUtcMidnight,
  );

  @override
  BillingDays billingDays(Account card, {DateTime? close}) {
    final schedule = _of(card);
    return (closing: schedule.closingDay, due: schedule.dueDay);
  }

  @override
  (DateTime, DateTime, DateTime) statementOf(Account card, DateTime day) =>
      _dates(_of(card).cycleFor(BusinessDate.of(day)));

  @override
  (DateTime, DateTime, DateTime) closedBy(Account card, DateTime day) {
    final schedule = _of(card);
    return _dates(
      schedule.cycleFor(schedule.lastCloseOn(BusinessDate.of(day))),
    );
  }

  @override
  int billedPeriods(Account card, Entry e, DateTime at) => 1;
}

/// A spending on the card.
Entry spend(
  String id,
  DateTime date,
  int amount, {
  EntryType type = EntryType.expense,
  int installments = 1,
  EntryMark? mark,
  String? refundOf,
  String account = 'card',
}) => Entry(
  id: id,
  date: date,
  type: type,
  amount: amount,
  account: account,
  category: '購物',
  installments: installments,
  mark: mark,
  refundOf: refundOf,
);

/// A card's book as the app would answer it, with what was asked of it
/// noted: a stand-in for the app.
final class FakeCards implements CardBook {
  FakeCards({
    Account? card,
    this.entries = const [],
    this.owed = 0,
    this.debt = 0,
    this.plans = const [],
    this.hidden = false,
    this.refuse = false,
    this.billing = const FixedBilling(),
    DateTime? today,
  }) : today = today ?? DateTime.utc(2026, 10, 25),
       card =
           card ??
           const Account(
             'card',
             '日常卡',
             AccountKind.card,
             0,
             closingDay: 20,
             dueDay: 5,
             limit: 50000,
           );

  Account card;
  final List<Entry> entries;
  final int owed;
  final int debt;
  final List<Entry> plans;
  bool hidden;

  /// Whether moving a close is refused.
  final bool refuse;
  bool gone = false;
  final changes = ChangeNotifier();

  /// The draft the composer was last opened on.
  Entry? drafted;

  /// What the page asked for, in order.
  final asked = <String>[];

  @override
  final BillingPolicy billing;

  /// The book's day, as the page's view ([FakeFrame]) gives it.
  final DateTime today;

  @override
  bool contains(String id) => !gone && id == card.id;

  @override
  Account account(String id) => card;

  @override
  Category category(String name) => Category(name, 'shopping', 0xFF5C9A83);

  @override
  String get mainAccount => 'bank';

  @override
  (DateTime, DateTime, DateTime) statement(Account card) =>
      billing.closedBy(card, today);

  @override
  int statementDue(Account card) => owed;

  @override
  CardBillStatus billStatus(Account card) => cardBillStatus(
    owed: owed,
    dueOn: BusinessDate(2026, 11, 5),
    payBy: BusinessDate(2026, 11, 5),
    today: BusinessDate(2026, 10, 25),
  );

  @override
  BusinessDayAnswer<BusinessDate> payBy(DateTime due) =>
      taiwanHolidays.onOrAfter(BusinessDate.of(due));

  @override
  int openedSince(Account card) => card.openedAfter(DateTime.utc(2026, 10, 20));

  @override
  List<Entry> unbilled(Account card) => [
    for (final e in entries.reversed)
      if (e.date.isAfter(DateTime.utc(2026, 10, 20)) &&
          !e.date.isAfter(today) &&
          e.installments < 2 &&
          e.type != EntryType.transfer)
        e,
  ];

  @override
  int spentSince(Account card) => unbilled(card).fold(
    openedSince(card),
    (sum, e) => e.type == EntryType.income ? sum - e.amount : sum + e.amount,
  );

  @override
  int notBilled(Account card) =>
      plans.fold(spentSince(card), (sum, e) => sum + nextBilled(e));

  @override
  int overpaid(Account card) => 0;

  @override
  DateTime nextClose(Account card) => billing
      .statementOf(card, statement(card).$2.add(const Duration(days: 1)))
      .$2;

  @override
  List<Entry> instalmentsOn(Account card) => plans;

  @override
  int billedPeriods(Entry e, DateTime at) => 2;

  @override
  int balance(String id) => -debt;

  @override
  int nextBilled(Entry e) => e.amount ~/ e.installments;

  @override
  int stillToBill(Entry e) => e.amount - 2 * (e.amount ~/ e.installments);

  @override
  List<Entry> entriesAfter(String id, DateTime end) => [
    for (final e in entries)
      if (e.date.isAfter(end)) e,
  ];

  @override
  Entry? byId(String id) {
    for (final e in entries) {
      if (e.id == id) return e;
    }
    return null;
  }

  /// The days a close may be moved to; null when it cannot be.
  (DateTime, DateTime)? range = (
    DateTime.utc(2026, 11, 14),
    DateTime.utc(2026, 11, 27),
  );

  @override
  (DateTime, DateTime)? closeMoveRange(Account card, DateTime scheduled) =>
      range;

  @override
  DateTime scheduledDay(Account card, DateTime scheduled) =>
      scheduled.add(const Duration(days: 1));

  @override
  void moveClose(String card, DateTime scheduled, DateTime closesOn) {
    if (refuse) throw StateError('refused');
    asked.add('move $card ${scheduled.day} ${closesOn.day}');
  }
}

/// The page's book, its changes and its frame, over [cards]: a stand-in
/// for the app, noting what the page asked of it in the cards' list.
final class FakeFrame implements BookView, BookEdits, ShellNav {
  FakeFrame(this.cards);

  final FakeCards cards;
  List<String> get asked => cards.asked;

  @override
  Listenable watch(Set<BookTopic> topics) => cards.changes;

  @override
  DateTime get today => cards.today;

  @override
  bool get amountsHidden => cards.hidden;

  @override
  List<BookAccount> openAccounts(AccountKind kind) => const [];

  @override
  bool contains(String id) => cards.contains(id);

  @override
  BookAccount account(String id) => throw UnimplementedError();

  @override
  int balance(String id) => cards.balance(id);

  @override
  int finalBalance(String id) => cards.balance(id);

  @override
  int worthOf(String account) => cards.balance(account);

  @override
  List<Entry> entriesOf(String id) => cards.entries;

  @override
  int effect(Entry entry, String id) =>
      entry.type == EntryType.income ? entry.amount : -entry.amount;

  @override
  Entry groupLead(Entry entry) => entry;

  @override
  TransferDrafts get transferDrafts =>
      TransferDrafts(main: cards.mainAccount, today: today);

  // The changes.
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
  Future<void> reconcile(BuildContext context, String id) async =>
      asked.add('reconcile $id');

  // The frame.
  @override
  void back() => asked.add('back');

  @override
  void open(PageKey page, {String? id}) => asked.add('open ${page.value}');

  @override
  Future<void> compose({required EntryType type, Entry? draft}) async {
    cards.drafted = draft;
    asked.add('compose ${type.name}');
  }

  @override
  void showEntry(Entry entry) => asked.add('show ${entry.id}');

  @override
  Future<bool> Function(String name, List<int> bytes)? get saveFile => null;
}

/// The app's looks, drawn plainly, noting in [asked] what was asked of
/// them; the account's form says [edited] (deleted or archived).
CardsLooks looks(List<String> asked, {bool edited = false}) => CardsLooks(
  glyphOf: (_) => Glyph.card,
  action: ({required icon, required label, required onTap, required solid}) =>
      TextButton(onPressed: onTap, child: Text(label)),
  entryRow: (book, entry, {required onOpen, required line}) => TextButton(
    // Where its mark's line goes on to, for a test to find it by.
    key: ValueKey((entry.id, above: line.above, below: line.below)),
    onPressed: () => onOpen(entry),
    child: Text(entry.id),
  ),
  dayHeading: (day, {required today}) => Text('${day.month}月${day.day}日'),
  billWords: (status, {postponed}) =>
      '${status.runtimeType}${postponed == null ? '' : ' $postponed'}',
  pickDate:
      (
        context, {
        required title,
        required selected,
        earliest,
        required latest,
        marked = const {},
      }) async {
        asked.add(
          'pick $title ${earliest?.day}-${latest.day} '
          '${[for (final d in marked) d.day]}',
        );
        return selected.subtract(const Duration(days: 2));
      },
  refusalShown: (context, command) {
    try {
      command();
      return true;
    } on StateError {
      asked.add('refused');
      return false;
    }
  },
  editAccount: (context, book, id) async {
    asked.add('edit $id');
    return edited;
  },
);

/// [child] on a screen.
Widget onScreen(Widget child) => MaterialApp(
  theme: appTheme(),
  home: Scaffold(body: child),
);
