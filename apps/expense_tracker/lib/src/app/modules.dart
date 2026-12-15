import 'package:kernel/kernel.dart';
import 'package:ledger_budgets/feature/budgets_book.dart' show BudgetsLooks;
import 'package:ledger_budgets/feature/budgets_module.dart';
import 'package:ledger_import_export/feature/import_export_module.dart';
import 'package:domain/data_exchange.dart' show FileText;
import 'package:ledger_import_export/feature/import_looks.dart'
    show ImportLooks;
import 'package:ledger_import_export/model/import_reads.dart' show ImportFiles;
import 'package:ledger_cards/feature/cards_looks.dart' show CardsLooks;
import 'package:ledger_cards/feature/cards_module.dart';
import 'package:ledger_investments/feature/investments_module.dart';
import 'package:ledger_loans/feature/loans_module.dart';
import 'package:ledger_recurring/feature/recurring_looks.dart'
    show RecurringLooks;
import 'package:ledger_recurring/feature/recurring_module.dart';
import 'package:ledger_reports/feature/report_book.dart' show ReportsLooks;
import 'package:ledger_reports/feature/reports_module.dart';

import '../core/ledger/journal/valuation.dart';
import '../core/diagnostics/error_log.dart';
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
import '../features/accounts/ui/account_action.dart';
import '../features/backup/model/backup_manager.dart';
import '../features/debts/model/ledger_debts.dart';
import '../features/import_export/model/ledger_imports.dart';
import 'ledger_budgets.dart';
import 'ledger_cards.dart';
import '../features/recurring/forms/recurring_editor.dart' show editRecurring;
import 'ledger_recurring.dart';
import 'ledger_import_reads.dart';
import 'ledger_investments.dart';
import 'ledger_reports.dart';
import 'ledger_book.dart';

/// The modules the app is built with, each taken in through the
/// contribution points: the one place that names a module's feature
/// (tooling/architecture_checks, package_dependencies_test). First the
/// app's own valuer of stocks and currencies from [host], then each
/// module, given [host]. Removing a module is its line here and its line
/// in pubspec.yaml; its records stay, and the accounts it claimed fall to
/// the balance sheet's unclaimed row.
///
/// The order of the lines is the order a point not read in an order of
/// its own (the balance sheet's claims) takes them in: an account two
/// modules claim counts in the first one's row, and the parity check
/// names it as a boundary to mend.
void installModules(Contributions contributions, ModuleHost host) {
  valueAsTheApp(contributions, host);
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
  );
  CardsModule.install(
    contributions,
    host,
    // The pages are given the app's book, LedgerBook (module_pages.dart).
    reads: (book) => LedgerCards((book as LedgerBook).ledger),
    looks: CardsLooks(
      glyphOf: iconFor,
      action: ({required icon, required label, required onTap}) =>
          AccountAction(icon: icon, label: label, onTap: onTap),
      entryRow: (book, entry, {required onOpen, required divider}) => EntryRow(
        ledger: (book as LedgerBook).ledger,
        entry: entry,
        onOpen: onOpen,
        divider: divider,
      ),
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
      edit: (context, book, {item, on}) async {
        final ledger = (book as LedgerBook).ledger;
        if (!await ensureAccount(context, ledger) || !context.mounted) return;
        await editRecurring(context, ledger, item: item, on: on);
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
    ),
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
      pickAccount:
          (context, {required title, required selected, required among}) =>
              pickOption<String>(
                context,
                title: title,
                selected: selected,
                columns: 3,
                options: [
                  for (final a in among)
                    Option(a.id, a.name, accountIcon(a), accountColor(a)),
                ],
              ),
      pickDate: pickDate,
      refusalShown: refusalShown,
      problemNote: problemNote,
      record: ErrorLog.instance.record,
      entryAmount: entryAmount,
      entrySpoken: entrySpoken,
      entryTone: entryTone,
      boardTooOld: boardTooOldWords,
      // Over the import's cap: not copied in, so not read (review 60).
      fileTooLarge: (error) =>
          error is PickedFileTooLarge ? error.maxBytes : null,
      readApart: readApart,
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
