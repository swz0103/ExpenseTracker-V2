import 'package:kernel/kernel.dart';
import 'package:ledger_import_export/feature/import_export_module.dart';
import 'package:ledger_loans/feature/loans_module.dart';
import 'package:ledger_reports/feature/report_book.dart' show ReportsLooks;
import 'package:ledger_reports/feature/reports_module.dart';

import '../core/ledger/journal/valuation.dart';
import '../core/diagnostics/error_log.dart';
import '../core/messages/problem_messages.dart';
import '../core/widgets/entry_tile.dart';
import '../core/widgets/icons.dart';
import '../features/debts/model/ledger_debts.dart';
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
  ImportExportModule.install(contributions, host);
}
