import 'package:core/fx/dated_figures.dart' show MarketHistory;
import 'package:core/foundation_values.dart' show PublicId;
import 'package:flutter/foundation.dart'
    show ChangeNotifier, Listenable, ValueNotifier;
import 'package:ledger_accounts/billing.dart' show BillingPolicy;
import 'package:ledger_entries/model/budget_reads.dart' show BudgetSpending;

import 'amount_visibility.dart';
import 'card_cycle.dart' show ScheduleBilling;
import 'cache/query_cache.dart';
import 'cache/topic.dart';
import 'cache/topic_notifier.dart';
import 'commands/account_commands.dart';
import 'commands/attachment_commands.dart';
import 'commands/budget_commands.dart';
import 'commands/capture_commands.dart';
import 'commands/category_commands.dart';
import 'commands/command_context.dart';
import 'commands/ledger_context.dart';
import 'commands/command_exceptions.dart';
import 'commands/entry_commands.dart';
import 'commands/goal_commands.dart';
import 'commands/holding_commands.dart';
import 'commands/recurring_commands.dart';
import 'review/review.dart' as review;
import 'persistence/ledger_data_source.dart';
import 'persistence/write_queue.dart';
import 'repositories/account_repository.dart';
import 'repositories/budget_repository.dart';
import 'repositories/capture_repository.dart';
import 'repositories/category_repository.dart';
import 'repositories/draft_repository.dart';
import 'repositories/book_settings_repository.dart';
import 'commands/book_settings_commands.dart';
import 'repositories/goal_repository.dart';
import 'repositories/holding_repository.dart';
import 'repositories/market_data_repository.dart';
import 'repositories/receipt_repository.dart';
import 'repositories/entry_repository.dart';
import 'trash_clock.dart';
import 'repositories/recurring_repository.dart';
import 'repositories/trash_repository.dart';
import 'models/models.dart';
import 'services/balance_service.dart';
import 'services/ledger_budget_spending.dart';
import 'services/entry_query_service.dart';
import 'services/entry_validator.dart';
import 'services/integrity_service.dart';
import 'services/recurring_service.dart';
import 'services/report_service.dart';
import 'services/name_service.dart';
import 'services/search_service.dart';
import 'review/review_index.dart';
import 'services/statement_service.dart';

export 'card_cycle.dart';

export 'package:ledger_accounts/billing.dart';

export 'review/review.dart' show NeedsReview;
export 'cache/topic.dart';
export 'commands/command_exceptions.dart';

export 'package:ledger_entries/rules.dart';

export 'services/integrity_service.dart'
    show IntegrityProblem, MissingAccount, MissingRefundOriginal, RecordKind;
export 'models/models.dart';

// The narrow parts a model takes in place of the whole ledger
// (docs/adr/0013-models-take-what-they-use.md).
export 'commands/category_commands.dart'
    show CategoryMerge, Merged, MergeRefused, MergeRefusal;
export 'commands/undo.dart' show Undo;
export 'commands/attachment_commands.dart' show AttachmentCommands;
export 'commands/capture_commands.dart' show CaptureCommands;
export 'commands/entry_commands.dart'
    show
        ClosedAccounts,
        EntryCommands,
        OriginalGone,
        OriginalInTrash,
        RestoreHold;
export 'commands/goal_commands.dart' show GoalCommands;
export 'commands/holding_commands.dart' show HoldingCommands;
export 'commands/recurring_commands.dart'
    show AutoBooking, HeldBooking, RecurringCommands;
export 'repositories/account_repository.dart' show AccountReader;
export 'repositories/budget_repository.dart' show BudgetReader;
export 'repositories/capture_repository.dart' show CaptureReader;
export 'repositories/category_repository.dart' show CategoryReader;
export 'repositories/draft_repository.dart' show DraftReader;
export 'repositories/goal_repository.dart' show GoalReader;
export 'repositories/book_settings_repository.dart' show BookSettingsReader;
export 'commands/book_settings_commands.dart' show BookSettingsCommands;
export 'repositories/recurring_repository.dart' show RecurringReader;
export 'services/balance_service.dart' show BalanceService, NetWorth;
export 'services/entry_query_service.dart' show EntryQueryService;
export 'services/entry_validator.dart' show EntryValidator;
export 'services/name_service.dart' show NameService;
export 'services/search_service.dart' show SearchService;
export 'services/recurring_service.dart' show RecurringService;
export 'services/statement_service.dart'
    show StatementService, entriesAfter, payByOf;
export 'repositories/entry_repository.dart' show EntryReader, newestFirst;
export 'repositories/holding_repository.dart'
    show HoldingReader, HoldingsByStatus;
export 'repositories/market_data_repository.dart' show MarketDataReader;
export 'services/report_service.dart' show ReportService;

/// The screens' book: accounts, categories, entries, holdings, budgets
/// and recurring items, with the sums the screens show. Holdings are
/// replayed from the starting positions and the investment entries, so
/// edits and deletions always recompute them.
final class Ledger extends ChangeNotifier {
  Ledger({
    required DateTime today,
    DateTime Function()? clock,
    required List<Account> accounts,
    Map<String, LoanTerms> loans = const {},
    required List<Category> categories,
    required List<Entry> entries,
    List<int>? entryPlaces,
    required List<Holding> holdings,
    required List<Budget> budgets,
    required List<Recurring> recurring,
    List<Goal> goals = const [],
    List<Capture> captures = const [],
    this.dataSource,
    Map<String, double> rates = const {},
    Map<String, double> sellRates = const {},
    List<Trashed> trash = const [],
    TrashClock? trashClock,
    Map<String, double> moves = const {},
    DateTime? quotedOn,
    Map<String, DateTime> quoteDays = const {},
    Set<String> typedQuotes = const {},
    MarketHistory? history,
    Map<String, String> receipts = const {},
    Map<String, String> drafts = const {},
    BrokerSettings? broker,
    List<AutoFix> autoFixes = const [],
    ReadHoldings? readHoldings,
    this.billing = const ScheduleBilling(),
  }) : _clock = clock ?? (() => today),
       _drafts = DraftRepository(drafts),
       _settings = BookSettingsRepository(broker: broker, autoFixes: autoFixes),
       _day = today,
       _trashClock = trashClock ?? TrashClock.byDay(clock ?? () => today),
       _receipts = ReceiptRepository(receipts),
       _market = MarketDataRepository(
         rates: rates,
         sellRates: sellRates,
         moves: moves,
         quotedOn: quotedOn,
         quoteDays: quoteDays,
         typedQuotes: typedQuotes,
         history: history,
         today: clock ?? (() => today),
       ),
       _trash = TrashRepository(trash),
       _accounts = AccountRepository(accounts, loans),
       _categories = CategoryRepository(categories),
       _entries = entryPlaces == null
           ? EntryRepository(entries)
           : EntryRepository.placed(entries, entryPlaces),
       _budgets = BudgetRepository(budgets),
       _recurring = RecurringRepository(recurring),
       _goals = GoalRepository(goals),
       _captures = CaptureRepository(captures) {
    _holdings = HoldingRepository(
      holdings,
      moveOf: _market.latestMoveOf,
      quoteDayOf: _market.quoteDayOf,
    );
    // Worked out on the book's worker as it opened, else here.
    if (readHoldings != null) {
      _holdings.adopt(readHoldings);
    } else {
      _holdings.replay(_entries.all, today: today, lenient: true);
    }
    for (final t in trash) {
      if (t.order case final order?) {
        _entries.reserve(order, id: t.entry.id);
      }
    }
    _entries.changes.follower = _review;
    amounts.addListener(_signal);
    final source = dataSource;
    if (source != null) {
      _writes = WriteQueue(source, problem: problem, onReloaded: _adopt);
    }
  }

  @override
  void dispose() {
    amounts.dispose();
    super.dispose();
  }

  /// Today, as a UTC midnight: from the clock, so a ledger left open
  /// past midnight moves on to the new day.
  DateTime get today => _clock();
  final DateTime Function() _clock;

  /// The day the screens last showed.
  DateTime _day;

  /// The trash's count of time, kept with the book: one for as long as
  /// the book is open, read again or not (review 134 #4).
  TrashClock _trashClock;

  /// How many days more the trash keeps [trashed] (`TrashClock.daysLeft`).
  int trashDaysLeft(Trashed trashed) => _trashClock.daysLeft(trashed.since);

  /// Tells the screens when the day has changed since they last looked,
  /// as when the app comes back the next morning; first, the trash looks
  /// at the time and lets go of what it no longer keeps (D77, COR-03).
  void checkDay() {
    final now = today;
    _trashClock.observe();
    entryCommands.expireTrash();
    if (now == _day) return;
    _day = now;
    // A trade an old book dated later joins the holdings on its day: the
    // stocks of those dated into the new day replayed (review 111, R111-2).
    _holdings.turnDay(_entries, today: now);
    // What was worked out for yesterday, such as the last statement,
    // is worked out again.
    notifyListeners();
  }

  /// Where changes are kept; none in the preview, which forgets them.
  final LedgerDataSource? dataSource;

  /// The last change the [data source] refused, for the screens to report.
  final problem = ValueNotifier<LedgerProblem?>(null);

  final AccountRepository _accounts;
  final CategoryRepository _categories;
  final EntryRepository _entries;
  final MarketDataRepository _market;
  late final HoldingRepository _holdings;
  final BudgetRepository _budgets;
  final RecurringRepository _recurring;
  final GoalRepository _goals;
  final CaptureRepository _captures;

  /// Entries deleted lately, newest first, until restored.
  final TrashRepository _trash;

  /// The photo of each entry's receipt, by entry id: a file name the
  /// phone keeps.
  final ReceiptRepository _receipts;

  /// The forms put aside in the composer, kept across a restart.
  final DraftRepository _drafts;

  /// The settings kept in the book, so its backups carry them (D146).
  final BookSettingsRepository _settings;

  /// The 隱藏金額 switch: amounts written as dots. Its changes reach the
  /// screens as a change of how amounts are shown, which leaves every sum
  /// worked out as it was.
  final amounts = AmountVisibility();

  /// The book's records by kind, to read; the commands change them.
  AccountReader get accounts => _accounts;
  CategoryReader get categories => _categories;
  EntryReader get entries => _entries;
  HoldingReader get holdings => _holdings;
  BudgetReader get budgets => _budgets;
  RecurringReader get recurring => _recurring;
  GoalReader get goals => _goals;
  CaptureReader get captures => _captures;
  TrashReader get trash => _trash;
  MarketDataReader get marketData => _market;
  ReceiptReader get receipts => _receipts;
  DraftReader get drafts => _drafts;
  BookSettingsReader get settings => _settings;

  /// The transfers the screens open the composer on, from and into the
  /// main account, dated today.
  TransferDrafts get transferDrafts =>
      TransferDrafts(main: _accounts.main, today: today);

  /// The account [id]; one of that name and no balance when the book has
  /// none, as for an entry whose account was never kept.
  Account account(String id) => _accounts.resolve(id);

  /// The terms kept for loan [id]; null when none are kept (D142).
  LoanTerms? loanOf(String id) => _accounts.loanOf(id);

  Category category(String name) => _categories.byName(name);

  Holding? holding(String code) => _holdings.byCode(code);

  /// Answers worked out once per change of what they rest on.
  final _cache = QueryCache();

  /// What [make] works out, kept under [key] until a topic of [reads]
  /// changes: for a model outside the ledger whose answers rest on the
  /// records (such as the investments' returns), kept as the ledger's own
  /// are. [key] holds every argument the answer depends on, the day
  /// included; hiding the amounts keeps it.
  T remember<T>(Object key, T Function() make, {required Set<Topic> reads}) =>
      _cache.remember(key, make, reads: reads);

  /// Counts and announces the changes of each topic.
  final _topics = TopicNotifier();

  /// Moves on with every change of what the sums are worked out from, so
  /// a screen that keeps sums of its own knows when to work them out
  /// again; hiding the amounts leaves it.
  int get revision => _topics.revision;

  /// How many times [topic] has changed, for a screen that keeps sums
  /// resting on some topics only.
  int revisionOf(Topic topic) => _topics.revisionOf(topic);

  /// Throws away what rests on [topics], and only that: a budget changed
  /// leaves every statement and balance worked out.
  void _forget(Set<Topic> topics) {
    _topics.count(topics);
    _cache.forget(topics);
  }

  /// Tells the screens of a change of every topic.
  @override
  void notifyListeners() => _changed(Topic.all);

  /// Tells the screens [topics] changed, after throwing away what rests on
  /// them; those listening to [watch] hear only of the topics they asked
  /// for.
  void _changed(Set<Topic> topics) {
    _forget(topics);
    super.notifyListeners();
    _topics.announce(topics);
  }

  /// Tells the screens of a change that leaves every sum as it was, such
  /// as hiding the amounts: nothing worked out is thrown away.
  void _signal() {
    super.notifyListeners();
    _topics.announce(const {Topic.display});
  }

  /// Changes of [topics] only, and of how amounts are shown: for a screen
  /// that need not be built again when, say, a budget changes.
  Listenable watch(Set<Topic> topics) => _topics.watch(topics);

  // Changes.

  String newId() => PublicId.generate().value;

  /// Hands the changes to the data source in turn; none without one.
  WriteQueue? _writes;

  /// Done once every change so far has reached the data source.
  Future<void> get settled => _writes?.settled ?? Future<void>.value();

  /// Whether every change made so far is kept: waits for [settled], and
  /// is false when the data source refused any change meanwhile (the book
  /// is then read back, without it). A book with no data source keeps
  /// nothing, and has nothing refused.
  Future<bool> keptAll() async {
    final writes = _writes;
    if (writes == null) return true;
    final before = writes.refused;
    await writes.settled;
    return writes.refused == before;
  }

  /// Queues [batch], each account in it with the terms its loan keeps
  /// now, so an account is never written without them (D142).
  void _keep(WriteBatch batch) =>
      _writes?.enqueue(batch.withLoans(_accounts.loanOf));

  // What is worked out from the records, and what writes them: built on
  // first use, all on the same repositories and cache.

  /// How a card bills: the one policy the statements, a card's page and
  /// 帳戶 read; the card's own schedule unless a test gives another.
  final BillingPolicy billing;

  late final balanceService = BalanceService(
    entries: _entries,
    accounts: _accounts,
    holdings: _holdings,
    market: _market,
    cache: _cache,
    today: _clock,
  );
  late final statementService = StatementService(
    entries: _entries,
    accounts: _accounts,
    balanceService: balanceService,
    billing: billing,
    cache: _cache,
    today: _clock,
  );
  late final reportService = ReportService(
    entries: _entries,
    accounts: _accounts,
    balances: balanceService,
    cache: _cache,
    today: _clock,
  );

  late final nameService = NameService(
    entries: _entries,
    categories: _categories,
    cache: _cache,
    today: _clock,
  );
  late final searchService = SearchService(
    entries: _entries,
    accounts: _accounts,
    cache: _cache,
  );
  late final entryQueryService = EntryQueryService(
    entries: _entries,
    accounts: _accounts,
    cache: _cache,
    today: _clock,
  );

  /// The book as the budgets' figures read it: one for the ledger's life,
  /// so the budgets module keeps one `BudgetService` over it
  /// (`BudgetService.of`), every figure read once.
  late final BudgetSpending budgetSpending = LedgerBudgetSpending(
    entries: _entries,
    categories: _categories,
    budgets: _budgets,
    reports: reportService,
    today: _clock,
    revision: () => revision,
  );
  late final recurringService = RecurringService(
    entries: _entries,
    accounts: _accounts,
    recurring: _recurring,
    market: _market,
    cache: _cache,
    today: _clock,
  );
  late final integrityService = IntegrityService(
    entries: _entries,
    accounts: _accounts,
    recurring: _recurring,
    trash: _trash,
  );
  late final entryValidator = EntryValidator(
    entries: _entries,
    accounts: _accounts,
    holdings: _holdings,
    entryQueryService: entryQueryService,
    balanceService: balanceService,
    today: _clock,
  );

  late final CommandContext _context = LedgerContext(
    today: () => today,
    stampTrash: () => _trashClock.stamp(),
    trashLetsGo: (since) => _trashClock.letsGo(since),
    problem: problem,
    newId: newId,
    changed: _changed,
    forget: _forget,
    signal: _signal,
    keep: _keep,
  );

  late final entryCommands = EntryCommands(
    context: _context,
    entryRepository: _entries,
    accountRepository: _accounts,
    categoryRepository: _categories,
    holdingRepository: _holdings,
    recurringRepository: _recurring,
    budgetRepository: _budgets,
    trashRepository: _trash,
    receiptRepository: _receipts,
    recurringService: recurringService,
    entryQueryService: entryQueryService,
    entryValidator: entryValidator,
  );
  late final accountCommands = AccountCommands(
    context: _context,
    accountRepository: _accounts,
    entryRepository: _entries,
    trashRepository: _trash,
    recurringRepository: _recurring,
    balanceService: balanceService,
  );
  late final categoryCommands = CategoryCommands(
    context: _context,
    categoryRepository: _categories,
    entryRepository: _entries,
    trashRepository: _trash,
    recurringRepository: _recurring,
    budgetRepository: _budgets,
  );
  late final budgetCommands = BudgetCommands(
    context: _context,
    budgetRepository: _budgets,
  );
  late final goalCommands = GoalCommands(
    context: _context,
    goalRepository: _goals,
  );
  late final captureCommands = CaptureCommands(
    context: _context,
    captures: _captures,
    entries: entryCommands,
    book: (entries: _entries, trash: _trash),
  );
  late final recurringCommands = RecurringCommands(
    context: _context,
    recurringRepository: _recurring,
    accounts: _accounts,
    recurringService: recurringService,
    entryCommands: entryCommands,
    entryValidator: entryValidator,
  );
  late final holdingCommands = HoldingCommands(
    context: _context,
    marketRepository: _market,
    holdingRepository: _holdings,
    entryRepository: _entries,
  );
  late final settingsCommands = BookSettingsCommands(
    context: _context,
    repository: _settings,
  );
  late final attachmentCommands = AttachmentCommands(
    context: _context,
    receiptRepository: _receipts,
    draftRepository: _drafts,
  );

  /// The records in an old shape, and those on 找不到的帳戶, kept as the
  /// entries change (review 112, R112-4).
  late final _review = ReviewIndex(
    entries: _entries,
    accounts: _accounts,
    categories: _categories,
    leftOut: () => _holdings.leftOut,
  );

  /// The records in an old shape the person should look at (decision
  /// D47): each kept with today's figures, none changed; for a screen to
  /// list, so they can be put right by hand. Whatever their day, as
  /// reading them off the whole book gives them (the tests' oracle,
  /// test/support/whole_book_review.dart); kept change by change, not
  /// read off it again ([ReviewIndex]).
  List<review.NeedsReview> recordsNeedingReview() => _review.records;

  /// Works out what [recordsNeedingReview] reads ahead of its first ask,
  /// a slice of the entries a step, [goOn] awaited before each (review
  /// 148 R148-2).
  Future<void> prepareReview(Future<bool> Function() goOn) =>
      _review.prepare(goOn);

  /// The records the book step moved to 找不到的帳戶 (D153) still on it,
  /// whatever their day, in the order written.
  List<Entry> recordsMovedAside() => _review.moved;

  /// Replaces everything with the contents of [fresh], for a demo reset.
  void resetTo(Ledger fresh) {
    _adopt(fresh);
    amounts.reset();
    notifyListeners();
  }

  /// Takes the contents of [fresh], as reloaded from the [data source].
  void _adopt(Ledger fresh) {
    _accounts.replaceWith(fresh._accounts.all, fresh._accounts.loans);
    _categories.replaceWith(fresh._categories.all);
    _entries.replaceWith(fresh._entries);
    _holdings.replaceStart(fresh._holdings.start);
    _budgets.replaceWith(fresh._budgets.all);
    _recurring.replaceWith(fresh._recurring.all);
    _goals.replaceWith(fresh._goals.all);
    _captures.replaceWith(fresh._captures.all);
    _trash.replaceWith(fresh._trash.all);
    // The book read again counts on with the same clock
    // (`keptTrashClock`), or one of its own where its count is another.
    _trashClock = fresh._trashClock;
    _receipts.replaceWith(fresh._receipts);
    _drafts.replaceWith(fresh._drafts);
    _settings.replaceWith(fresh._settings);
    _market.replaceWith(fresh._market);
    _day = fresh.today;
    _holdings.replay(_entries.all, today: today, lenient: true);
    notifyListeners();
    _settings.tell();
  }
}
