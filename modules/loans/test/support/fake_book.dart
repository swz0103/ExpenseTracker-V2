import 'dart:math' as math;

import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_entries/rules.dart' show RecordIssue;
import 'package:ledger_loans/src/feature/loans_looks.dart';
import 'package:ledger_loans/src/model/debts_reads.dart';
import 'package:shell/book.dart';

/// A book of a few accounts and entries, as a module's page reads it,
/// with what its pages asked of it noted: a stand-in for the app.
final class FakeBook implements BookView, BookEdits, ShellNav, DebtsReads {
  FakeBook({
    required List<BookAccount> accounts,
    this.balances = const {},
    this.finals = const {},
    this.entries = const {},
    this.owed = const {},
    this.hidden = false,
    this.leads = const {},
    this.trashed = 0,
    this.gone = false,
    this.away = const [],
  }) : _accounts = {for (final a in accounts) a.id: a};

  final Map<String, BookAccount> _accounts;
  final Map<String, int> balances;

  /// What an account holds once what is dated ahead has come, where that
  /// is not its balance.
  final Map<String, int> finals;
  final Map<String, List<Entry>> entries;
  final Map<String, List<(Entry, int)>> owed;
  bool hidden;

  /// The spending each entry was part of, by its id.
  final Map<String, Entry> leads;

  /// How many deleted entries name each account.
  final int trashed;

  /// What the loan form says: deleted or archived there.
  final bool gone;

  /// The accounts put away.
  final List<String> away;
  final changes = ChangeNotifier();

  /// What the pages asked for, in order.
  final asked = <String>[];

  @override
  Listenable watch(Set<BookTopic> topics) => changes;

  @override
  DateTime get today => DateTime.utc(2026, 10, 4);

  @override
  bool get amountsHidden => hidden;

  @override
  List<BookAccount> openAccounts(AccountKind kind) => [
    for (final a in _accounts.values)
      if (a.kind == kind && !away.contains(a.id)) a,
  ];

  @override
  bool contains(String id) => _accounts.containsKey(id);

  @override
  BookAccount account(String id) => _accounts[id]!;

  @override
  int balance(String id) => balances[id] ?? 0;

  @override
  int finalBalance(String id) => finals[id] ?? balance(id);

  @override
  int worthOf(String account) => balance(account);

  @override
  List<Entry> entriesOf(String id) => entries[id] ?? const [];

  @override
  int effect(Entry entry, String id) => entry.amount;

  @override
  Entry groupLead(Entry entry) => leads[entry.id] ?? entry;

  @override
  TransferDrafts get transferDrafts =>
      TransferDrafts(main: 'bank', today: today);

  // The changes.
  @override
  void rename(String id, String name) => asked.add('rename $id $name');

  @override
  bool usedOutsideTrash(String id) => entriesOf(id).isNotEmpty;

  @override
  int trashedNaming(String id) => trashed;

  @override
  void discardTrashedNaming(String id) => asked.add('discard $id');

  @override
  VoidCallback? removeAccount(String id) {
    asked.add('remove $id');
    return () => asked.add('undo $id');
  }

  @override
  String explain(RecordIssue issue) => '還有沒結清的款項';

  @override
  Future<bool> settleAndArchive(
    BuildContext context,
    String id,
    int left,
  ) async {
    asked.add('settle $id $left');
    return true;
  }

  @override
  VoidCallback? unarchive(String id) {
    asked.add('unarchive $id');
    return () => asked.add('undo $id');
  }

  @override
  Future<void> addLoan(BuildContext context) async => asked.add('addLoan');

  @override
  Future<bool> editLoan(BuildContext context, String id) async {
    asked.add('editLoan $id');
    return gone;
  }

  @override
  Future<void> reconcile(BuildContext context, String id) async =>
      asked.add('reconcile $id');

  // The frame.
  @override
  void back() => asked.add('back');

  @override
  void open(PageKey page, {String? id}) => asked.add('open ${page.value} $id');

  /// The draft the composer was last opened on.
  Entry? drafted;

  @override
  Future<void> compose({required EntryType type, Entry? draft}) async {
    drafted = draft;
    asked.add('compose ${type.name} ${draft?.account}>${draft?.to}');
  }

  @override
  void showEntry(Entry entry) => asked.add('show ${entry.id}');

  @override
  Future<bool> Function(String name, List<int> bytes)? get saveFile => null;

  // The people and loans, worked out as the app does, from the balances.
  @override
  List<String> peopleOwing() => [
    for (final a in openAccounts(AccountKind.receivable)) a.id,
  ];

  @override
  int owedByPeople() => peopleOwing().fold(0, (sum, id) => sum + owedFrom(id));

  @override
  int owedToPeople() =>
      peopleOwing().fold(0, (sum, id) => sum + math.max(0, -balance(id)));

  @override
  List<String> openLoans() => [
    for (final a in openAccounts(AccountKind.loan)) a.id,
  ];

  @override
  List<String> archived() => away;

  @override
  int owedOnLoans() => openLoans().fold(0, (sum, id) => sum + owedOn(id));

  @override
  int owedFrom(String person) => balance(person) > 0 ? balance(person) : 0;

  @override
  int owedOn(String loan) => balance(loan) < 0 ? -balance(loan) : 0;

  @override
  double? paidShare(String loan) {
    final principal = account(loan).principal;
    if (principal == null || principal <= 0) return null;
    return (principal - owedOn(loan)) / principal;
  }

  @override
  List<(Entry, int)> owedBy(String person) => owed[person] ?? const [];

  /// The app's looks, drawn plainly: an action's words, solid or not, and
  /// a new person of the name asked for.
  LoansLooks get looks => LoansLooks(
    action: ({required icon, required label, required onTap, required solid}) =>
        solid
        ? FilledButton(onPressed: onTap, child: Text(label))
        : TextButton(onPressed: onTap, child: Text(label)),
    addPerson: (book, name) {
      final id = 'new-$name';
      asked.add('addPerson $name');
      _accounts[id] = BookAccount(
        id: id,
        name: name,
        kind: AccountKind.receivable,
        currency: 'TWD',
      );
      return id;
    },
  );

  /// [page] as a module's page is given it, on the record [id].
  PageContext page({String? id}) =>
      PageContext(book: this, edits: this, nav: this, id: id);
}

/// A transfer of [amount] from [from] to [to] on [date].
Entry transfer(
  String id,
  DateTime date,
  int amount, {
  required String from,
  required String to,
  String note = '',
}) => TransferDrafts.between(
  id: id,
  date: date,
  from: from,
  to: to,
  amount: amount,
  note: note,
);

/// [child] in the app's theme, on a phone of 390 by 844.
Widget onPhone(Widget child) => MaterialApp(
  theme: appTheme(),
  home: Scaffold(body: child),
);
