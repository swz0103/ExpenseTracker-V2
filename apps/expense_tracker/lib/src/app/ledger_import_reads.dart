import 'package:ledger_import_export/model/import_book.dart';
import 'package:ledger_import_export/model/import_reads.dart'
    show ImportFiles, ImportReads;

import '../core/ledger/ledger.dart';
import '../features/import_export/model/ledger_imports.dart';

/// What an import reads of [ledger] ([LedgerImports]): its readers,
/// services and rules, and the entries lately deleted.
LedgerImports importBookOf(Ledger ledger) => LedgerImports(
  accountReader: ledger.accounts,
  categoryReader: ledger.categories,
  entryReader: ledger.entries,
  queries: ledger.entryQueryService,
  validator: ledger.entryValidator,
  marketData: ledger.marketData,
  recurring: ledger.recurring,
  trashed: [for (final t in ledger.trash.all) t.entry],
  today: ledger.today,
  newId: ledger.newId,
);

/// What 匯入與匯出 reads and changes of [ledger] ([ImportReads]): an
/// import's reads made anew for each read ([importBookOf]), the open
/// accounts, the one change through the entries' commands, and [files]
/// (the backup manager's, when the phone has one: modules.dart).
final class LedgerImportReads extends LedgerImportWrites
    implements ImportReads {
  LedgerImportReads(this.ledger, {this.files}) : super(ledger.entryCommands);

  final Ledger ledger;

  @override
  final ImportFiles? files;

  @override
  ImportBook importBook() => importBookOf(ledger);

  @override
  List<Account> get openAccounts => ledger.accounts.open;
}
