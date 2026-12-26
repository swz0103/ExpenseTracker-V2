import 'package:flutter/material.dart';

import 'package:design/dialogs.dart';
import 'package:design/display/amount.dart';
import 'package:design/design_system.dart';

import '../../../core/ledger/ledger.dart';
import '../../../core/widgets/pickers.dart';
import '../../../core/widgets/problem_note.dart';

import '../model/settlement.dart';

import 'package:design/words/done_messages.dart';

import '../../../core/messages/flow_messages.dart';

import 'account_editor_state.dart';

import 'package:design/words/words.dart';

/// True when [ledger] has an open account, after offering to add one if
/// it has none: entries, imports and recurring items all need one.
Future<bool> ensureAccount(BuildContext context, Ledger ledger) async {
  if (ledger.accounts.open.isNotEmpty) return true;
  final add = await confirm(
    context,
    FlowWords.needAccount,
    FlowWords.addAccount,
    body: FlowWords.needAccountBody,
  );
  if (add && context.mounted) await editAccount(context, ledger);
  return ledger.accounts.open.isNotEmpty && context.mounted;
}

/// Opens the account form: a new account, or [account] to change. Saving
/// writes to [ledger] directly. True when the account was deleted or
/// archived, so the page showing it should go back. A new one opens in
/// [currency] when given.
Future<bool> editAccount(
  BuildContext context,
  Ledger ledger, {
  Account? account,
  AccountKind? kind,
  String? currency,
  String? lastFour,
}) async {
  final gone = await showSheet<bool>(
    context,
    (_) => AccountEditor(
      ledger: ledger,
      account: account,
      kind: kind,
      currency: currency,
      lastFour: lastFour,
    ),
  );
  return gone ?? false;
}

/// Opens the form of a loan: a new one, from 代墊與借貸, or [loan] to
/// change. True when it was deleted or archived.
Future<bool> editLoan(
  BuildContext context,
  Ledger ledger, {
  Account? loan,
}) async {
  final gone = await showSheet<bool>(
    context,
    (_) => AccountEditor(ledger: ledger, account: loan, kind: AccountKind.loan),
  );
  return gone ?? false;
}

class AccountEditor extends StatefulWidget {
  const AccountEditor({
    super.key,
    required this.ledger,
    this.account,
    this.kind,
    this.currency,
    this.lastFour,
  });

  final Ledger ledger;
  final Account? account;

  /// The currency a new account opens in; the home one when null.
  final String? currency;

  /// The last four digits a new card opens with, as a notice of a payment
  /// told them; null for none.
  final String? lastFour;

  /// The kind a new account opens as.
  final AccountKind? kind;

  @override
  State<AccountEditor> createState() => AccountEditorState();
}

/// Archives [account], settling it first when something is left once what
/// is dated ahead has come: the account picked, of its currency, takes
/// the balance or pays the debt ([settlementOf], D120). With no
/// such account, says so and offers to add one, or to keep [account] as
/// it is. Told with 復原, which takes the settlement back too (D82).
/// Whether it was archived; a refusal of the ledger is said. [left] is
/// what is left, when the caller has just worked it out.
Future<bool> settleAndArchive(
  BuildContext context,
  Ledger ledger,
  Account account, {
  int? left,
}) async {
  left ??= ledger.balanceService.finalBalance(account.id);
  Entry? settlement;
  if (left != 0) {
    final into = await _settleInto(context, ledger, account, owing: left < 0);
    if (into == null || !context.mounted) return false;
    final made = settlementOf(
      ledger.balanceService,
      account,
      into,
      id: ledger.newId(),
    );
    if (!refusalShown(
      context,
      () => ledger.entryCommands.addSettlement(made, account.id),
    )) {
      return false;
    }
    // The entry as the book holds it, the one its undo takes back.
    settlement = ledger.entries.byId(made.id);
  }
  Undo? undo;
  final archived = refusalShown(
    context,
    () => undo = ledger.accountCommands.setArchived(account.id, archived: true),
  );
  if (!archived) {
    if (settlement != null) ledger.entryCommands.takeBack([settlement]);
    return false;
  }
  if (undo case final undo?) {
    showUndo(context, DoneWords.archived(account.name), () {
      undo();
      if (settlement != null) ledger.entryCommands.takeBack([settlement]);
    });
  }
  return true;
}

/// The account [account]'s balance goes to, or its debt is paid from
/// ([owing]): picked among the open ones of its currency. With none,
/// offers to add one (and picks again) or to keep [account]; null when
/// the person keeps it or picks nothing.
Future<String?> _settleInto(
  BuildContext context,
  Ledger ledger,
  Account account, {
  required bool owing,
}) async {
  for (;;) {
    if (!context.mounted) return null;
    final options = accountOptions(
      ledger,
      currency: account.currency,
      // Money is held there: not a debt, nor another person.
      where: (a) =>
          a.id != account.id &&
          !a.kind.isDebt &&
          a.kind != AccountKind.receivable,
    );
    if (options.isNotEmpty) {
      return pickOption<String>(
        context,
        title: owing ? SettleWords.payFrom : SettleWords.moveTo,
        selected: null,
        columns: 3,
        options: options,
      );
    }
    final add = await confirm(
      context,
      SettleWords.noAccount(currencyName(account.currency)),
      FlowWords.addAccount,
      body: SettleWords.noAccountBody(account.name),
      cancel: Words.keep,
    );
    if (!add || !context.mounted) return null;
    await editAccount(context, ledger, currency: account.currency);
  }
}
