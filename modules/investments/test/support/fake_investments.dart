import 'dart:async';

import 'package:design/feedback.dart' show showNote;
import 'package:design/theme.dart';
import 'package:domain/investments.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_entries/rules.dart' show RecordIssue;
import 'package:ledger_investments/src/calc/past_splits.dart';
import 'package:ledger_investments/src/calc/returns.dart';
import 'package:ledger_investments/src/calc/stock_names.dart';
import 'package:ledger_investments/src/feature/investments_looks.dart';
import 'package:ledger_investments/src/feature/investments_page_book.dart';
import 'package:ledger_investments/src/model/investments_book.dart';
import 'package:ledger_investments/src/model/past_trades.dart';
import 'package:shell/book.dart';

/// A trade of [code]: a buy, a sale or a dividend.
Entry trade(
  String id,
  EntryType type,
  DateTime date,
  int amount, {
  String code = '2330',
  int shares = 0,
  int fee = 0,
}) => Entry(
  id: id,
  date: date,
  type: type,
  amount: amount,
  account: 'bank',
  category: investmentCategory,
  holding: code,
  shares: shares,
  fee: fee,
);

/// The closes the app fetches, as the pages hear them.
final class FakeQuotes extends ChangeNotifier implements Quotes {
  @override
  bool busy = false;

  @override
  String? problem;

  final refreshed = <bool>[];

  @override
  Future<void> refresh({bool force = false}) async => refreshed.add(force);

  /// The prices typed, by code, in the order typed.
  final typed = <(String, double)>[];

  @override
  Future<void> typeClose(String code, double price) async =>
      typed.add((code, price));

  void tell() => notifyListeners();
}

/// The short names kept, as the app would keep them.
final class FakeShortNames extends ChangeNotifier implements ShortNamesKept {
  FakeShortNames([Map<String, String> names = const {}]) : names = {...names};

  final Map<String, String> names;

  @override
  String? of(String code) => names[code];

  @override
  void keep(String code, String? name) {
    name == null ? names.remove(code) : names[code] = name;
    notifyListeners();
  }
}

/// A stock's closes: [line] at once, or [partial] first and then [line]
/// once [more] completes.
final class FakePrices implements PriceHistory {
  FakePrices(this.line, {this.partial, this.wait = false, this.fails});

  PriceLine line;
  final PriceLine? partial;
  final bool wait;
  final more = Completer<void>();
  final asked = <DateTime>[];

  /// What [history] throws once [partial] is heard, if anything.
  final Error? fails;

  @override
  Future<PriceLine> history(
    String code,
    DateTime from, {
    void Function(PriceLine closes)? onPartial,
  }) async {
    asked.add(from);
    if (partial case final p?) onPartial?.call(p);
    if (wait) await more.future;
    if (fails case final error?) throw error;
    return line;
  }
}

/// A book of fixed holdings and trades, answering as the app's does.
final class FakeInvestments implements InvestmentsBook {
  FakeInvestments({
    this.holdings = const [],
    this.entries = const [],
    this.lots = const {},
    this.quoted = const {},
    this.started = const {},
    this.ever = const {},
    this.etfs = const {},
    this.foreign = const {},
    this.paid = const {},
    this.quotedOn,
    this.typedDays = const {},
    this.olderDays = const {},
    this.untold = const {},
    this.quotes,
    ShortNamesKept? shortNames,
    this.prices,
    this.hidden = false,
    DateTime? day,
  }) : today = day ?? DateTime.utc(2026, 10, 9),
       shortNames = shortNames ?? FakeShortNames();

  @override
  final List<Holding> holdings;

  /// Every entry of the book, in the order written.
  final List<Entry> entries;

  @override
  Iterable<String> get codes => {for (final e in entries) ?e.holding};

  final Map<String, List<Lot>> lots;
  final Set<String> quoted;
  final Set<String> started;
  final Map<String, Holding> ever;
  final Set<String> etfs;
  final Set<String> foreign;

  /// The dividends received, by (year, month).
  final Map<(int, int), int> paid;

  @override
  final DateTime? quotedOn;

  /// The day of each price typed by hand that stands, by code.
  final Map<String, DateTime> typedDays;

  /// The day of each close that is older than [quotedOn], by code.
  final Map<String, DateTime> olderDays;

  /// The stocks no source told the latest day's move of.
  final Set<String> untold;

  @override
  DateTime? olderClose(String code) => olderDays[code];

  @override
  DateTime? typedOn(String code) => typedDays[code];

  @override
  final Quotes? quotes;

  @override
  final ShortNamesKept shortNames;

  @override
  late final FakePast past = FakePast(this);

  @override
  final PriceHistory? prices;

  /// What the pages kept in the error log, by what they were doing.
  final recorded = <String>[];

  @override
  void record(String what, Object error, [StackTrace? stack]) =>
      recorded.add(what);

  /// Whether the page's view hides amounts ([FakeFrame]).
  bool hidden;

  /// The book's day, as the page's view ([FakeFrame]) gives it; moved on
  /// by a test to cross a month's end.
  DateTime today;

  final changes = ChangeNotifier();

  @override
  Holding? holding(String code) {
    for (final h in holdings) {
      if (h.code == code) return h;
    }
    return null;
  }

  @override
  bool startedWith(String code) => started.contains(code);

  @override
  int sharesOn(String code, DateTime day) {
    var shares = holding(code)?.shares ?? 0;
    for (final e in tradesInBookOrder(code)) {
      if (!e.date.isAfter(day)) continue;
      shares -= switch (e.type) {
        EntryType.buy => e.shares,
        EntryType.sell => -e.shares,
        _ => e.shares,
      };
    }
    return shares;
  }

  @override
  List<Entry> tradesOf(String code) =>
      [...tradesInBookOrder(code)]..sort(newestFirst);

  @override
  List<Entry> tradesInBookOrder(String code) => [
    for (final e in entries)
      if (e.holding == code) e,
  ];

  @override
  int get marketValue => holdings.fold(0, (sum, h) => sum + h.value);

  @override
  int get costBasis => holdings.fold(0, (sum, h) => sum + h.cost);

  @override
  int get dayChange => holdings.fold(0, (sum, h) => sum + h.change);

  @override
  int get worthBeforeDay => worthBefore(
    holdings.where((h) => !olderDays.containsKey(h.code) && moveTold(h.code)),
  );

  @override
  bool moveTold(String code) => !untold.contains(code);

  @override
  int get lateCloses => olderDays.length;

  @override
  int get realizedGain => holdings.fold(0, (sum, h) => sum + h.realized);

  @override
  int get dividendsPaid => holdings.fold(0, (sum, h) => sum + h.dividends);

  @override
  int dividendsIn(int year, int month) => paid[(year, month)] ?? 0;

  @override
  bool hasQuote(String code) => quoted.contains(code);

  @override
  List<Lot> lotsOf(String code) => lots[code] ?? const [];

  @override
  double? reshapedBy(String code, DateTime day) => null;

  @override
  Holding? everHeld(String code) => ever[code] ?? holding(code);

  @override
  Comparator<Entry> get newestFirst => (a, b) {
    final byDay = b.date.compareTo(a.date);
    return byDay != 0 ? byDay : b.id.compareTo(a.id);
  };

  @override
  String get mainAccount => 'bank';

  @override
  bool isEtf(String code) => etfs.contains(code);

  @override
  bool inForeignCurrency(String code) => foreign.contains(code);

  @override
  late final Returns returns = Returns(this, today: today);
}

/// 過往投資 over the entries of a [FakeInvestments] that can be added to, as
/// the app keeps it over its ledger.
final class FakePast implements PastTrades {
  FakePast(this._book);

  final FakeInvestments _book;

  /// What choosing files gives, or throws.
  List<StatementFile>? files;
  Exception? choosingFails;

  /// What reading them gives, asked with a password or none.
  StatementRead Function(String? password)? reads;

  /// Why the book refuses what is kept next; it takes it when null.
  String? refusal;

  /// The passwords tried, none for the first reading.
  final tried = <String?>[];

  /// What fetching the names throws; they are had when null.
  Exception? namesFail;

  StockNames names = StockNames(const {'0050': '元大台灣50', '2330': '台積電'});

  @override
  bool choosesFiles = true;

  var _ids = 0;

  @override
  String newId() => 'past-${_ids++}';

  @override
  List<Entry> get written => [
    for (final e in _book.entries)
      if (e.isPast && !isKeptSplit(e)) e,
  ]..sort(_book.newestFirst);

  @override
  List<Entry> splitsOf(String code) => [
    for (final e in _book.entries)
      if (e.holding == code && isKeptSplit(e)) e,
  ];

  @override
  int sharesOf(String code) => pastSharesHeld([
    for (final e in _book.entries)
      if (e.isPast && e.holding == code) e,
  ], _book.holding(code)?.shares ?? 0);

  @override
  DateTime undatedDayOf(String code) => DateTime.utc(2026, 1, 1);

  @override
  // Exception to undo rule: the pages tell it with 復原.
  void Function() keep(
    List<Entry> trades, {
    Iterable<String> replacing = const [],
  }) {
    if (refusal case final why?) throw StateError(why);
    final ids = {...replacing};
    final was = [
      for (final e in _book.entries)
        if (ids.contains(e.id)) e,
    ];
    void put(List<Entry> next, Set<String> gone) {
      _book.entries
        ..removeWhere((e) => gone.contains(e.id))
        ..addAll(next);
      _book.changes.notifyListeners();
    }

    put(trades, ids);
    return () => put(was, {for (final e in trades) e.id});
  }

  @override
  Future<StockNames> stocks() async {
    if (namesFail case final error?) throw error;
    return names;
  }

  @override
  Future<List<StatementFile>?> chooseFiles() async {
    if (choosingFails case final error?) throw error;
    return files;
  }

  @override
  Future<StatementRead> read(
    List<StatementFile> files, {
    String? password,
  }) async {
    tried.add(password);
    return reads!(password);
  }
}

/// What the app draws for the pages: [picked] as the day, and a change
/// refused said as a note.
InvestmentsLooks fakeLooks({DateTime? picked}) => InvestmentsLooks(
  pickDate: (context, {required title, required selected, required latest}) =>
      Future.value(picked),
  refusalShown: (context, command) {
    try {
      command();
      return true;
    } on StateError catch (error) {
      showNote(context, error.message);
      return false;
    }
  },
);

/// The frame a page is given: the book's view, its edits and the shell's
/// navigation, noting what it was asked.
final class FakeFrame implements BookView, BookEdits, ShellNav {
  FakeFrame(this.book);

  final FakeInvestments book;
  final asked = <String>[];

  /// What the composer was opened from, each time.
  final drafts = <Entry?>[];

  @override
  Listenable watch(Set<BookTopic> topics) => book.changes;

  @override
  DateTime get today => book.today;

  @override
  bool get amountsHidden => book.hidden;

  @override
  List<BookAccount> openAccounts(AccountKind kind) => const [];

  @override
  bool contains(String id) => false;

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
  int effect(Entry entry, String id) => 0;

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

  @override
  void back() => asked.add('back');

  @override
  void open(PageKey page, {String? id}) => asked.add('open ${page.value} $id');

  @override
  Future<void> compose({required EntryType type, Entry? draft}) async {
    drafts.add(draft);
    asked.add('compose ${type.name} ${draft?.holding} ${draft?.account}');
  }

  @override
  void showEntry(Entry entry) => asked.add('show ${entry.id}');

  @override
  Future<bool> Function(String name, List<int> bytes)? get saveFile => null;
}

/// [child] on a page of the app's theme, [height] tall.
Future<void> onScreen(
  WidgetTester tester,
  Widget child, {
  double height = 2400,
  double width = 420,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: appTheme(),
      home: Scaffold(body: child),
    ),
  );
  await tester.pumpAndSettle();
}

/// [book] as the pages draw it, over its frame's view.
InvestmentsPageBook pageBook(FakeInvestments book) =>
    InvestmentsPageBook(book, FakeFrame(book));

/// The faults a chart kept in the error log, by what it was doing.
final faults = <String>[];

/// Keeps a fault in [faults], as the app's error log would.
void keepFault(String what, Object error, [StackTrace? stack]) =>
    faults.add(what);
