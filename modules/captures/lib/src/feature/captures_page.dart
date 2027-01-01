import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:ledger_entries/model.dart' show EntryType;

import '../calc/capture_draft.dart';
import '../calc/capture_groups.dart';
import '../model/captures_book.dart';
import '../model/mail_access.dart';
import '../model/words.dart';
import 'access_sheet.dart';
import 'bill_sheet.dart';
import 'capture_group_card.dart';
import 'captures_foot.dart';
import 'captures_looks.dart';
import 'mail_sheet.dart';
import 'quiet_row.dart';

/// 通知匣: the purchases read from outside the book, a card at a time,
/// ticked and booked in one go. A tap on one opens it in 記一筆 to change
/// it first. One the book seems to have already is left unticked, and so
/// is one in a mail that may not be from who it says.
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

  void _book(BuildContext context, List<CaptureDraft> ticked) => scope.tell(
    context,
    CaptureWords.didBook(ticked.length),
    // Exception to undo rule: told as one, just above.
    () => scope.book.book([for (final d in ticked) d.entry]),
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
    if (scope.mail case MailAccess(on: true, bill: BillLock.wrong))
      QuietRow(
        label: CaptureWords.bill,
        value: CaptureWords.billWrong,
        onTap: () => showBillAccess(context, scope.mail),
      ),
    if (scope.book.done.length case final done when done > 0)
      QuietRow(
        label: CaptureWords.done,
        value: '$done',
        onTap: () => scope.nav.open(CapturesPages.done),
      ),
  ];

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: scope.changes,
    builder: (context, _) {
      final drafts = draftsOf(scope.book, payer: _payer);
      final ticked = drafts.where(_isTicked).toList();
      final ids = {for (final d in ticked) d.capture.id};
      final sum = ticked.fold(0, (sum, d) => sum + d.capture.amount);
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
                if (drafts.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: Space.s6),
                    child: EmptyState(
                      glyph: Glyph.inbox,
                      color: AppColors.accent,
                      message: CaptureWords.none,
                    ),
                  ),
                for (final group in groupsOf(drafts))
                  Padding(
                    padding: const EdgeInsets.only(bottom: Space.s3),
                    child: CaptureGroupCard(
                      scope: scope,
                      group: group,
                      ticked: ids,
                      onTick: (draft) => setState(
                        () => _byHand[draft.capture.id] = !_isTicked(draft),
                      ),
                      onOpen: _open,
                      onPickCard: () => _pickCard(context, group).ignore(),
                      onPickPayer: () => _pickPayer(context, group).ignore(),
                      onSkip: () => _skip(context, group.ids),
                      onAll: _whole.contains(_nameOf(group))
                          ? null
                          : () => setState(() => _whole.add(_nameOf(group))),
                    ),
                  ),
                ..._foot(context),
              ],
            ),
          ),
          if (drafts.any((d) => d.ready))
            CapturesFoot(
              count: ticked.length,
              sum: scope.money(sum),
              spokenSum: scope.spoken(sum),
              onSkip: () => _skip(context, ids),
              onBook: () => _book(context, ticked),
            ),
        ],
      );
    },
  );
}
