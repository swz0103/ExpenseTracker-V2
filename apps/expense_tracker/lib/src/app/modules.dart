import 'package:core/foundation_values.dart' show Currency;
import 'package:design/design_system.dart' show ActionButton;
import 'package:design/display/amount.dart' show currencyName;
import 'package:design/theme.dart' show AppColors, shownColor;
import 'package:flutter/widgets.dart' show BuildContext, Color;
import 'package:kernel/kernel.dart';
import 'package:ledger_budgets/feature.dart';
import 'package:ledger_captures/feature.dart';
import 'package:ledger_goals/feature.dart';
import 'package:ledger_recap/feature.dart';
import 'package:ledger_import_export/feature.dart';
import 'package:domain/data_exchange.dart' show FileText;
import 'package:ledger_import_export/ledger_import_export.dart'
    show ImportFiles;
import 'package:ledger_cards/feature.dart';
import 'package:ledger_investments/feature.dart';
import 'package:ledger_loans/feature.dart';
import 'package:ledger_lottery/feature.dart';
import 'package:ledger_rates/feature.dart';
import 'package:ledger_recurring/feature.dart';
import 'package:ledger_reports/feature.dart';
import 'package:shell/book.dart' show BookView, ShellNav;

import '../core/diagnostics/error_log.dart';
import '../core/ledger/repositories/market_data_repository.dart'
    show ListsStocks;
import '../core/messages/amount_messages.dart' show boardTooOldWords;
import '../core/messages/problem_messages.dart';
import '../core/platform/picked_file.dart';
import '../../design_system/display/status.dart'
    show budgetFigure, budgetLead, budgetLook, cardBillWords;
import '../core/widgets/calculator.dart';
import '../core/widgets/entry_tile.dart';
import '../core/widgets/icons.dart';
import '../core/widgets/pickers.dart';
import '../core/widgets/problem_note.dart';
import '../features/accounts/forms/account_editor.dart'
    show editAccount, ensureAccount;
import '../features/backup/model/backup_manager.dart';
import '../features/debts/model/debts.dart' show addPerson;
import '../features/debts/model/ledger_debts.dart';
import '../features/import_export/model/ledger_imports.dart';
import '../features/lottery/model/lottery_feed.dart';
import '../features/lottery/model/lottery_numbers.dart';
import '../features/rates/model/rate_feed.dart';
import '../features/rates/model/rates_kept.dart';
import 'ledger_budgets.dart';
import 'ledger_cards.dart';
import '../features/recurring/forms/recurring_editor.dart' show editRecurring;
import 'ledger_recurring.dart';
import 'card_picker.dart';
import 'ledger_captures.dart';
import 'ledger_goals.dart';
import 'ledger_recap.dart';
import 'ledger_import_reads.dart';
import 'ledger_investments.dart';
import 'ledger_lottery.dart';
import 'ledger_heard_trades.dart';
import 'ledger_rates.dart';
import 'ledger_reports.dart';
import 'ledger_book.dart';

/// The modules the app is built with, each taken in through the
/// contribution points: the one place that names a module's feature
/// (tooling/architecture_checks, package_dependencies_test). Each module
/// is given [host]. Removing a module is its line here and its line in
/// pubspec.yaml; its records stay.
///
/// The order of the lines is the order a point not read in an order of
/// its own takes them in.
void installModules(Contributions contributions, ModuleHost host) {
  LoansModule.install(
    contributions,
    host,
    // The pages are given the app's book, LedgerBook (module_pages.dart).
    debts: (book) {
      final ledger = (book as LedgerBook).ledger;
      return LedgerDebts(
        accounts: ledger.accounts,
        balances: ledger.balanceService,
        reports: ledger.reportService,
      );
    },
    looks: LoansLooks(
      action: ({
        required icon,
        required label,
        required onTap,
        required solid,
      }) => ActionButton(icon: icon, label: label, onTap: onTap, solid: solid),
      addPerson: (book, name) {
        final ledger = (book as LedgerBook).ledger;
        return addPerson(ledger.accountCommands, ledger.newId, name);
      },
    ),
  );
  CardsModule.install(
    contributions,
    host,
    // The pages are given the app's book, LedgerBook (module_pages.dart).
    reads: (book) => LedgerCards((book as LedgerBook).ledger),
    looks: CardsLooks(
      glyphOf: iconFor,
      action: ({
        required icon,
        required label,
        required onTap,
        required solid,
      }) => ActionButton(icon: icon, label: label, onTap: onTap, solid: solid),
      entryRow: (book, entry, {required onOpen, required line}) => EntryRow(
        ledger: (book as LedgerBook).ledger,
        entry: entry,
        onOpen: onOpen,
        line: line,
        // On the card's own page.
        on: entry.account,
      ),
      dayHeading: (day, {required today}) => DayHeading(day, among: today),
      billWords: cardBillWords,
      pickDate: pickDate,
      refusalShown: refusalShown,
      // The app's form, as an account is written through the ledger.
      editAccount: (context, book, id) {
        final ledger = (book as LedgerBook).ledger;
        return editAccount(context, ledger, account: ledger.account(id));
      },
    ),
  );
  BudgetsModule.install(
    contributions,
    host,
    // The pages are given the app's book, LedgerBook (module_pages.dart).
    reads: (book) => LedgerBudgets((book as LedgerBook).ledger),
    looks: BudgetsLooks(
      glyphOf: iconFor,
      calculator: showCalculator,
      statusLook: budgetLook,
      lead: budgetLead,
      figure: budgetFigure,
      amountTap:
          ({
            required label,
            required onTap,
            required minor,
            required currency,
          }) => AmountTap(
            label: label,
            onTap: onTap,
            minor: minor,
            currency: currency,
          ),
    ),
  );
  GoalsModule.install(
    contributions,
    host,
    // The pages are given the app's book, LedgerBook (module_pages.dart).
    reads: (book) => LedgerGoals((book as LedgerBook).ledger),
    looks: GoalsLooks(
      glyphOf: iconFor,
      calculator: showCalculator,
      amountTap:
          ({
            required label,
            required onTap,
            required minor,
            required currency,
          }) => AmountTap(
            label: label,
            onTap: onTap,
            minor: minor,
            currency: currency,
          ),
      refusalShown: refusalShown,
    ),
  );
  RecapModule.install(
    contributions,
    host,
    // The pages are given the app's book, LedgerBook (module_pages.dart).
    reads: (book) => LedgerRecap((book as LedgerBook).ledger),
    looks: RecapLooks(
      glyphOf: iconFor,
      problemNote: problemNote,
      record: ErrorLog.instance.record,
    ),
  );
  CapturesModule.install(
    contributions,
    host,
    // The pages are given the app's book, LedgerBook, with whether the
    // phone's notices and the person's mail are read (module_pages.dart,
    // settings_page.dart).
    reads: (book, nav) =>
        LedgerCaptures((book as LedgerBook).ledger, names: _listsOf(nav)),
    sources: (book) => (book as LedgerBook).captures,
    looks: CapturesLooks(
      categoryLook: (book, name) {
        final category = (book as LedgerBook).ledger.category(name);
        return (iconFor(category.icon), shownColor(Color(category.color)));
      },
      cardLook: (book, id) {
        final card = (book as LedgerBook).ledger.account(id);
        return (accountIcon(card), accountColor(card));
      },
      pickCard:
          (context, book, {required title, required skip, required digits}) =>
              pickCardOf(
                context,
                (book as LedgerBook).ledger,
                title,
                skip: skip,
                digits: digits,
              ),
      pickPayer:
          (
            context,
            book, {
            required title,
            required selected,
            required among,
          }) => pickAccountOf(
            context,
            title,
            selected: selected,
            among: [
              for (final a in among) (book as LedgerBook).ledger.account(a.id),
            ],
          ),
      pickStock: (context, page, {required title}) {
        final ledger = (page.book as LedgerBook).ledger;
        return pickStock(
          context,
          names: LedgerHeardTrades(ledger, names: _listsOf(page.nav)).stocks(),
          held: ledger.holdings.all,
          title: title,
        );
      },
      refusalShown: refusalShown,
    ),
  );
  LotteryModule.install(
    contributions,
    host,
    // The pages and the button on 更多 are given the app's book,
    // LedgerBook, with the winning numbers (module_pages.dart).
    reads: _lotteryOf,
    changes: (book) => _lotteryOf(book).changes,
  );
  RatesModule.install(
    contributions,
    host,
    // As the lottery's: the rates come with the app's book.
    reads: _ratesOf,
    changes: (book) => _ratesOf(book).changes,
    type: _typeSum,
  );
  RecurringModule.install(
    contributions,
    host,
    // The pages are given the app's book, LedgerBook (module_pages.dart).
    reads: (book) => LedgerRecurring((book as LedgerBook).ledger),
    looks: RecurringLooks(
      glyphOf: iconFor,
      refusalShown: refusalShown,
      // The app's form, as an item is booked through the ledger; first
      // making sure there is an account to book it to.
      edit: (context, book, {item}) async {
        final ledger = (book as LedgerBook).ledger;
        if (!await ensureAccount(context, ledger) || !context.mounted) return;
        await editRecurring(context, ledger, item: item);
      },
    ),
  );
  InvestmentsModule.install(
    contributions,
    host,
    // The pages are given the app's book, LedgerBook, and its frame,
    // AppShellNav, with the market feed (module_pages.dart); 更多 gives
    // no frame.
    reads: (book, nav) => LedgerInvestments(
      (book as LedgerBook).ledger,
      market: nav is AppShellNav ? nav.market : null,
      files: book.files,
    ),
    looks: const InvestmentsLooks(
      pickDate: pickDate,
      refusalShown: refusalShown,
    ),
    onFees: (nav) => (nav as AppShellNav).openBrokerFee(),
  );
  ReportsModule.install(
    contributions,
    host,
    reads: (book) => LedgerReports((book as LedgerBook).ledger),
    looks: ReportsLooks(
      glyphOf: iconFor,
      entryRow: (book, entry, {required onOpen, required divider}) => EntryRow(
        ledger: (book as LedgerBook).ledger,
        entry: entry,
        onOpen: onOpen,
        divider: divider,
      ),
      problemNote: problemNote,
      record: ErrorLog.instance.record,
    ),
  );
  ImportExportModule.install(
    contributions,
    host,
    // 設定 gives its cards the app's book, LedgerBook (settings_page.dart),
    // with the backup manager's files when the phone has one.
    reads: (book) {
      final ledger = book as LedgerBook;
      final files = ledger.files;
      return LedgerImportReads(
        ledger.ledger,
        files: files == null ? null : _BackupFiles(files),
      );
    },
    looks: ImportLooks(
      ensureAccount: (context, book) =>
          ensureAccount(context, (book as LedgerBook).ledger),
      pickAccount: (
        context, {
        required title,
        required selected,
        required among,
      }) => pickAccountOf(context, title, selected: selected, among: among),
      pickDate: pickDate,
      refusalShown: refusalShown,
      problemNote: problemNote,
      record: ErrorLog.instance.record,
      entryMark: (book, entry) => entryMark((book as LedgerBook).ledger, entry),
      entryAmount: entryAmount,
      entrySpoken: entrySpoken,
      entryTone: entryTone,
      boardTooOld: boardTooOldWords,
      // Over the import's cap: not copied in, so not read.
      fileTooLarge: (error) =>
          error is PickedFileTooLarge ? error.maxBytes : null,
      readApart: readApart,
      readInvoicesApart: readInvoicesApart,
      sliceDue: sliceDue,
      writeApart: writeApart,
    ),
  );
}

/// The backup manager's file picker and saver, as 匯入與匯出 reads and
/// saves files.
final class _BackupFiles implements ImportFiles {
  _BackupFiles(this._manager);

  final BackupManager _manager;

  @override
  Future<FileText?> readFile() => _manager.readFile();

  @override
  Future<bool> exportFile(String name, String text) =>
      _manager.exportFile(name, text);
}

/// The invoices and winning numbers of the app's [book].
LedgerLottery _lotteryOf(BookView book) {
  final LedgerBook(:ledger, :lottery) = book as LedgerBook;
  return LedgerLottery(ledger, lottery ?? LotteryFeed(LotteryNumbers()));
}

/// Where the names of the listed stocks come from in the frame [nav]; null
/// where it has no market feed, as in the preview.
ListsStocks? _listsOf(ShellNav nav) => switch (nav) {
  AppShellNav(:final ListsStocks market) => market,
  _ => null,
};

/// The rates of the app's [book].
LedgerRates _ratesOf(BookView book) =>
    LedgerRates((book as LedgerBook).rates ?? RateFeed(RatesKept()));

/// A new sum of [code] typed on the calculator, from nothing, with that
/// currency's own decimals; one no account is kept in is typed whole.
Future<int?> _typeSum(BuildContext context, {required String code}) async {
  final cents =
      Currency.supported.contains(code) && Currency.scaleOf(code) == 2;
  final typed = await showCalculator(
    context,
    title: currencyName(code),
    initial: 0,
    color: AppColors.accent,
    unit: code,
  );
  return typed == null || cents ? typed : typed * 100;
}
