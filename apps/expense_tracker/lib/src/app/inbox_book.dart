import '../core/ledger/ledger.dart';
import '../features/reminders/model/inbox_apply.dart';

/// [ledger] as the inbox is applied to it. On its own, not in
/// `ledger_session.dart`: that opens a phone's encrypted file, which the
/// preview, built for the browser, cannot take in.
InboxBook inboxBookOf(Ledger ledger) => (
  recurring: ledger.recurring,
  service: ledger.recurringService,
  commands: ledger.recurringCommands,
  entries: ledger.entries,
  refusal: ledger.entryValidator.validate,
  record: ledger.entryCommands.addAll,
  isOpen: (account) => !(ledger.accounts.byId(account)?.archived ?? true),
);
