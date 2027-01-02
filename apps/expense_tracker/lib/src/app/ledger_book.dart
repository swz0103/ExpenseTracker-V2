import 'package:flutter/widgets.dart';
import 'package:ledger_captures/ledger_captures.dart' show CaptureSources;
import 'package:shell/book.dart';

import '../core/ledger/ledger.dart';
import '../core/messages/validation_messages.dart';
import '../core/navigation/nav.dart';
import '../core/platform/sync_job.dart';
import '../features/accounts/forms/account_editor.dart' as accounts;
import '../features/accounts/forms/reconcile_sheet.dart';
import '../features/backup/model/backup_manager.dart';
import '../features/lottery/model/lottery_feed.dart';
import '../features/rates/model/rate_feed.dart';

/// The book as a module's page reads and changes it ([BookView],
/// [BookEdits]), over the app's [ledger]: the one place a module's page
/// reaches the ledger, and only for what the shell's interfaces name.
final class LedgerBook implements BookView, BookEdits {
  const LedgerBook(
    this.ledger, {
    this.files,
    this.lottery,
    this.rates,
    this.captures = const CaptureSources(),
  });

  final Ledger ledger;

  /// Where files are read from and saved to, for 匯入與匯出 and the
  /// statements of 過往投資; null where
  /// the phone (or a preview) has none.
  final BackupManager? files;

  /// The invoice lottery's winning numbers, for 發票對獎 and its button on
  /// 更多; null where no page asks for them.
  final LotteryFeed? lottery;

  /// The rates 匯率 and its button on 更多 show; null where no page asks
  /// for them.
  final RateFeed? rates;

  /// Where 通知匣 hears of purchases from.
  final CaptureSources captures;

  BookAccount _view(Account a) {
    final terms = ledger.loanOf(a.id);
    final loan = a.kind == AccountKind.loan;
    return BookAccount(
      id: a.id,
      name: a.name,
      kind: a.kind,
      currency: a.currency,
      principal: a.principal,
      rate: ledger.loanOf(a.id)?.rate,
      months: ledger.loanOf(a.id)?.months,
      repay: ledger.loanOf(a.id)?.repay?.name,
      start: a.kind == AccountKind.loan
          ? ledger.balanceService.loanStart(a)
          : null,
      changedOn: ledger.loanOf(a.id)?.changedOn,
      paid: a.kind == AccountKind.loan
          ? ledger.balanceService.loanPaid(a.id)
          : const [],
      paidWhole: a.kind == AccountKind.loan
          ? ledger.balanceService.loanPaidWhole(a.id)
          : const [],
      paidPeriods: terms?.anchor?.periods,
      paidAsOf: terms?.anchor?.asOf,
      marks: loan ? ledger.balanceService.loanMarks(a.id) : const [],
      unmarked: loan ? ledger.balanceService.loanUnmarked(a.id) : const [],
      prepay: switch (terms?.prepay) {
        final p? => (kind: p.kind.name, on: p.on, keep: p.keep),
        null => null,
      },
      dueDay: loan ? a.dueDay : null,
    );
  }

  static Topic _topic(BookTopic topic) => switch (topic) {
    BookTopic.entries => Topic.entries,
    BookTopic.accounts => Topic.accounts,
    BookTopic.categories => Topic.categories,
    BookTopic.market => Topic.market,
    BookTopic.budgets => Topic.budgets,
    BookTopic.recurring => Topic.recurring,
    BookTopic.goals => Topic.goals,
    BookTopic.captures => Topic.captures,
  };

  @override
  Listenable watch(Set<BookTopic> topics) =>
      ledger.watch({for (final t in topics) _topic(t)});

  @override
  DateTime get today => ledger.today;

  @override
  bool get amountsHidden => ledger.amounts.hidden;

  @override
  List<BookAccount> openAccounts(AccountKind kind) => [
    for (final a in ledger.accounts.open)
      if (a.kind == kind) _view(a),
  ];

  @override
  bool contains(String id) => ledger.accounts.contains(id);

  @override
  BookAccount account(String id) => _view(ledger.account(id));

  @override
  int balance(String id) => ledger.balanceService.balance(id);

  @override
  int finalBalance(String id) => ledger.balanceService.finalBalance(id);

  @override
  int worthOf(String account) =>
      ledger.balanceService.worthOf(ledger.account(account));

  @override
  List<Entry> entriesOf(String id) => ledger.balanceService.entriesOf(id);

  @override
  int effect(Entry entry, String id) => ledger.balanceService.effect(entry, id);

  @override
  Entry groupLead(Entry entry) => ledger.entryQueryService.groupLead(entry);

  @override
  TransferDrafts get transferDrafts => ledger.transferDrafts;

  @override
  void rename(String id, String name) => ledger.accountCommands.updateAccount(
    ledger.account(id).copyWith(name: name),
  );

  @override
  bool usedOutsideTrash(String id) =>
      ledger.accountCommands.usedOutsideTrash(id);

  @override
  int trashedNaming(String id) =>
      ledger.accountCommands.trashedNaming(id).length;

  @override
  // Exception to undo rule: the module's page asks first (PersonPage).
  void discardTrashedNaming(String id) => ledger.entryCommands.discardTrashed(
    ledger.accountCommands.trashedNaming(id),
  );

  @override
  VoidCallback? removeAccount(String id) =>
      // Exception to undo rule: the module's page tells it with 復原.
      ledger.accountCommands.removeAccount(id);

  @override
  String explain(RecordIssue issue) =>
      validationMessage(issue, figures: !amountsHidden);

  @override
  Future<bool> settleAndArchive(BuildContext context, String id, int left) =>
      accounts.settleAndArchive(
        context,
        ledger,
        ledger.account(id),
        left: left,
      );

  @override
  VoidCallback? unarchive(String id) =>
      // Exception to undo rule: the module's page tells it with 復原.
      ledger.accountCommands.setArchived(id, archived: false);

  @override
  Future<void> addLoan(BuildContext context) =>
      accounts.editLoan(context, ledger);

  @override
  Future<bool> editLoan(BuildContext context, String id) =>
      accounts.editLoan(context, ledger, loan: ledger.account(id));

  @override
  Future<void> reconcile(BuildContext context, String id) =>
      reconcileAccount(context, ledger, ledger.account(id));

  /// The same book as another of the same ledger, so a page's report
  /// kept for it is kept across rebuilds.
  @override
  bool operator ==(Object other) =>
      other is LedgerBook &&
      identical(other.ledger, ledger) &&
      identical(other.files, files) &&
      identical(other.lottery, lottery) &&
      identical(other.rates, rates) &&
      identical(other.captures, captures);

  @override
  int get hashCode => Object.hash(
    identityHashCode(ledger),
    identityHashCode(files),
    identityHashCode(lottery),
    identityHashCode(rates),
    identityHashCode(captures),
  );
}

/// The app frame as a module's page asks it ([ShellNav]), over the app's
/// [Nav]: a module's page opens as the [ModuleRoute] [route] makes of
/// it, returning to the page its module names.
final class AppShellNav implements ShellNav {
  const AppShellNav(this._nav, {required this.route});

  final Nav _nav;
  final ModuleRoute Function(PageKey page, {String? id}) route;

  @override
  void back() => _nav.back();

  @override
  void open(PageKey page, {String? id}) => _nav.open(route(page, id: id));

  @override
  Future<void> compose({required EntryType type, Entry? draft}) =>
      _nav.compose(type: type, draft: draft);

  @override
  void showEntry(Entry entry) => _nav.showEntry(entry);

  @override
  Future<bool> Function(String name, List<int> bytes)? get saveFile =>
      _nav.saveFile;

  /// 券商手續費, a page of the app's own.
  void openBrokerFee() =>
      _nav.open(AppRoutes.settingsPart(SettingsDestination.brokerFee));

  /// The app's closes and rates, for the investments module's pages; none
  /// in the preview.
  SyncJob? get market => _nav.market;
}
