import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:ledger_entries/model.dart' show Entry, EntryType;

import '../calc/capture_draft.dart';
import '../calc/capture_groups.dart';
import '../calc/trade_draft.dart';
import '../model/captures_book.dart';
import '../model/mail_access.dart';
import '../model/words.dart';
import 'access_sheet.dart';
import 'bill_sheet.dart';
import 'capture_group_card.dart';
import 'captures_foot.dart';
import 'captures_looks.dart';
import 'lock_sheet.dart';
import 'mail_sheet.dart';
import 'quiet_row.dart';
import 'statements_sheet.dart';
import 'trade_group_card.dart';

/// 通知匣: the purchases read from outside the book, a card at a time,
/// ticked and booked in one go. A tap on one opens it in 記一筆 to change
/// it first. One the book seems to have already is left unticked, and so
/// is one in a mail that may not be from who it says. The trades in shares
/// are a group of their own, booked with the rest.
class CapturesPage extends StatefulWidget {
  const CapturesPage({super.key, required this.scope});

  final CapturesScope scope;

  @override
  State<CapturesPage> createState() => _CapturesPageState();
}

class _CapturesPageState extends State<CapturesPage> {
  CapturesScope get scope => widget.scope;

  /// What was ticked or unticked by hand, by the capture's id; the others
  /// are ticked as [_isTicked] says.
  final _byHand = <String, bool>{};

  /// The account picked to pay the e-invoices; until one is, the one that
  /// paid the last.
  String? _payer;

  /// The account picked to settle the trades; until one is, the one the
  /// last was settled on.
  String? _settler;

  /// The stocks of the names statements say: as the person said on this
  /// page, and as the exchanges list them.
  final _told = <String, String>{};
  final _listed = <String, String>{};

  /// The names the exchanges' lists were asked for.
  final _asked = <String>{};

  /// The long groups shown whole, by what tells them apart.
  final _whole = <String>{};

  bool _isTicked(CaptureDraft draft) =>
      draft.ready &&
      (_byHand[draft.capture.id] ?? !(draft.like || draft.capture.unverified));

  static String _nameOf(CaptureGroup group) => group.invoices
      ? CaptureWords.invoices
      : group.unread
      ? CaptureWords.unread
      : group.card?.id ?? group.digits ?? CaptureWords.noCard;

  String? _codeOf(String name) =>
      _told[name] ?? scope.book.trades.codeOf(name) ?? _listed[name];

  /// The trades that wait, as they would be booked; the stocks not known
  /// among them are looked for in the exchanges' lists, once.
  List<TradeDraft> _trades() {
    final trades = tradesIn(
      scope.book,
      account: _settler,
      codeOf: _codeOf,
      byHand: _byHand,
    );
    final names = {
      for (final t in trades)
        if (t.code == null && _asked.add(t.trade.name)) t.trade.name,
    };
    if (names.isNotEmpty) _lookFor(names).ignore();
    return trades;
  }

  Future<void> _lookFor(Set<String> names) async {
    final found = await scope.book.trades.listed(names);
    if (found.isNotEmpty && mounted) setState(() => _listed.addAll(found));
  }

  void _book(BuildContext context, List<Entry> ticked) => scope.tell(
    context,
    CaptureWords.didBook(ticked.length),
    // Exception to undo rule: told as one, just above.
    () => scope.book.book(ticked),
  );

  void _skip(BuildContext context, Iterable<String> ids) => scope.tell(
    context,
    CaptureWords.didSkip(ids.length),
    // Exception to undo rule: told as one, just above.
    () => scope.book.ignore(ids),
  );

  void _open(CaptureDraft draft) {
    if (scope.book.entryOf(draft.capture) case final entry?) {
      scope.nav.showEntry(entry);
      return;
    }
    scope.nav.compose(type: EntryType.expense, draft: draft.entry).ignore();
  }

  void _openTrade(BuildContext context, TradeDraft draft) {
    if (draft.code == null) {
      _pickStock(context, draft.trade.name).ignore();
      return;
    }
    scope.nav.compose(type: draft.entry.type, draft: draft.entry).ignore();
  }

  /// Asks which stock a statement calls [name]; every trade of that name
  /// is then of it.
  Future<void> _pickStock(BuildContext context, String name) async {
    final code = await scope.looks.pickStock(context, scope.page, title: name);
    if (code != null && mounted) setState(() => _told[name] = code);
  }

  Future<void> _pickSettler(BuildContext context, String? selected) async {
    final picked = await scope.looks.pickPayer(
      context,
      scope.page.book,
      title: CaptureWords.whichSettler,
      selected: selected,
      among: scope.book.trades.accounts,
    );
    if (picked != null && mounted) setState(() => _settler = picked);
  }

  Future<void> _pickCard(BuildContext context, CaptureGroup group) async {
    final digits = group.digits!;
    final picked = await scope.looks.pickCard(
      context,
      scope.page.book,
      title: CaptureWords.whichCard(digits),
      skip: CaptureWords.skipAll,
      digits: digits,
    );
    if (picked == null || !context.mounted) return;
    if (picked == CaptureCard.none) {
      _skip(context, group.ids);
      return;
    }
    final name = scope.page.book.account(picked).name;
    scope.tell(
      context,
      CaptureWords.didCard(digits, name),
      // Exception to undo rule: told as one, just above.
      () => scope.book.endsIn(picked, digits),
    );
  }

  Future<void> _pickPayer(BuildContext context, CaptureGroup group) async {
    final picked = await scope.looks.pickPayer(
      context,
      scope.page.book,
      title: CaptureWords.whichPayer,
      selected: group.card?.id,
      among: scope.book.payers,
    );
    if (picked != null && mounted) setState(() => _payer = picked);
  }

  List<Widget> _foot(BuildContext context) => [
    if (scope.access.offered && !scope.access.on)
      QuietRow(
        label: CaptureWords.access,
        value: CaptureWords.accessOff,
        onTap: () => showNoticeAccess(context, scope.access),
      ),
    if (scope.mail case MailAccess(
      on: true,
      stuck: true,
      busy: false,
      :final problem?,
    ))
      QuietRow(
        label: CaptureWords.mail,
        value: problem,
        onTap: () => showMailAccess(context, scope.mail),
      ),
    if (scope.mail case MailAccess(on: true, bill: MailLock.wrong))
      QuietRow(
        label: CaptureWords.bill,
        value: CaptureWords.billWrong,
        onTap: () => showBillAccess(context, scope.mail),
      ),
    if (scope.mail case MailAccess(on: true, tradesOn: true, :final trades)
        when trades != MailLock.open)
      QuietRow(
        label: CaptureWords.statements,
        value: lockWords(trades),
        onTap: () => showStatementsAccess(context, scope.mail),
      ),
    if (scope.book.done.length case final done when done > 0)
      QuietRow(
        label: CaptureWords.done,
        value: '$done',
        onTap: () => scope.nav.open(CapturesPages.done),
      ),
  ];

  Widget _group(BuildContext context, CaptureGroup group, Set<String> ticked) =>
      CaptureGroupCard(
        scope: scope,
        group: group,
        ticked: ticked,
        onTick: (draft) =>
            setState(() => _byHand[draft.capture.id] = !_isTicked(draft)),
        onOpen: _open,
        onPickCard: () => _pickCard(context, group).ignore(),
        onPickPayer: () => _pickPayer(context, group).ignore(),
        onSkip: () => _skip(context, group.ids),
        onAll: _allOf(_nameOf(group)),
      );

  Widget _tradeGroup(BuildContext context, List<TradeDraft> trades) =>
      TradeGroupCard(
        scope: scope,
        drafts: latestFirst(trades),
        onTick: (draft) =>
            setState(() => _byHand[draft.capture.id] = !draft.ticked),
        onOpen: (draft) => _openTrade(context, draft),
        onPickAccount: () =>
            _pickSettler(context, trades.first.account?.id).ignore(),
        onSkip: (draft) => _skip(context, [draft.capture.id]),
        onAll: _allOf(CaptureWords.trades),
      );

  /// What shows all of the long group [name]; null once it is.
  VoidCallback? _allOf(String name) =>
      _whole.contains(name) ? null : () => setState(() => _whole.add(name));

  /// The button at the foot, for what is ticked of [drafts] and [trades];
  /// null while nothing could be.
  Widget? _ticked(
    BuildContext context,
    List<CaptureDraft> drafts,
    List<TradeDraft> trades,
  ) {
    if (!drafts.any((d) => d.ready) && !trades.any((t) => t.ready)) return null;
    final spent = drafts.where(_isTicked).toList();
    final traded = trades.where((t) => t.ticked).toList();
    final sum = traded.isEmpty
        ? spent.fold(0, (sum, d) => sum + d.capture.amount)
        : null;
    return CapturesFoot(
      count: spent.length + traded.length,
      sum: sum == null ? null : scope.money(sum),
      spokenSum: sum == null ? null : scope.spoken(sum),
      onSkip: () => _skip(context, {
        for (final d in spent) d.capture.id,
        for (final t in traded) t.capture.id,
      }),
      onBook: () => _book(context, [
        for (final d in spent) d.entry,
        for (final t in traded) t.entry,
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: scope.changes,
    builder: (context, _) {
      final drafts = draftsOf(scope.book, payer: _payer);
      final trades = _trades();
      final ids = {for (final d in drafts.where(_isTicked)) d.capture.id};
      return Column(
        children: [
          Expanded(
            child: HeadedList(
              padding: const EdgeInsets.fromLTRB(
                Space.s5,
                0,
                Space.s5,
                Space.s4,
              ),
              header: CenterHeader(CaptureWords.title, onBack: scope.nav.back),
              children: [
                const SizedBox(height: Space.s2),
                if (drafts.isEmpty && trades.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: Space.s6),
                    child: EmptyState(
                      glyph: Glyph.inbox,
                      color: AppColors.accent,
                      message: CaptureWords.none,
                    ),
                  ),
                for (final card in [
                  if (trades.isNotEmpty) _tradeGroup(context, trades),
                  for (final group in groupsOf(drafts))
                    _group(context, group, ids),
                ])
                  Padding(
                    padding: const EdgeInsets.only(bottom: Space.s3),
                    child: card,
                  ),
                ..._foot(context),
              ],
            ),
          ),
          ?_ticked(context, drafts, trades),
        ],
      );
    },
  );
}
