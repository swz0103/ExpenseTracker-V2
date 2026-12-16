import 'package:design/dialogs.dart';
import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/display/date.dart';
import 'package:design/display/shown.dart';
import 'package:design/glyphs.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/done_messages.dart';
import 'package:design/words/words.dart';
import 'package:flutter/material.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_entries/rules.dart' show ArchivedOwing;
import 'package:shell/book.dart';

import '../calc/advance.dart';
import '../model/debts_reads.dart';
import '../model/words.dart';
import 'advance_look.dart';
import 'debts_page.dart';

/// The page of one person paid for: what they owe and for how long, 幫忙付
/// and 收回 (all that is owed, which can be changed), each sum still owed
/// with its days, and everything with them.
class PersonPage extends StatelessWidget {
  const PersonPage({
    super.key,
    required this.page,
    required this.debts,
    required this.personId,
  });

  final PageContext page;
  final DebtsReads debts;
  final String personId;

  BookView get _book => page.book;
  ShellNav get _nav => page.nav;
  Shown get _shown => Shown(_book.amountsHidden);

  /// Opens the composer on money paid for [person] from the main account
  /// ([lend]), or on money paid back, all that is owed by default.
  void _move(BookAccount person, {required bool lend}) {
    final drafts = _book.transferDrafts;
    _nav.compose(
      type: EntryType.transfer,
      draft: lend
          ? drafts.lend(person.id)
          : drafts.payBack(person.id, owed: _book.balance(person.id)),
    );
  }

  /// What a sum paid for someone was for: its note, else the spending
  /// it was part of.
  String _what(Entry e) {
    if (TransferDrafts.isOpeningOwed(e)) return Words.owedFromStart;
    if (e.note.isNotEmpty) return e.note;
    final lead = _book.groupLead(e);
    if (!identical(lead, e) && lead.type == EntryType.expense) {
      return lead.merchant.isNotEmpty ? lead.merchant : lead.category;
    }
    return Words.lend;
  }

  Future<void> _rename(BuildContext context, BookAccount person) async {
    final name = await askText(
      context,
      LoansWords.rename,
      initial: person.name,
    );
    if (name == null || name == person.name) return;
    page.edits.rename(person.id, name);
  }

  /// Deletes [person]: one with dealings kept is archived instead, so
  /// what was written stays. Either is told with 復原 and not asked first
  /// (D82), unless deleted entries in the trash still name them: those go
  /// for good with them, which cannot be undone, so it is asked (D78).
  /// One who still owes money, or is owed it, once what is dated ahead
  /// has come, is not archived as they are (DEB-01): asked whether to
  /// settle first, as the account form does
  /// ([BookEdits.settleAndArchive], review 35); kept, the page stays.
  Future<void> _delete(BuildContext context, BookAccount person) async {
    final edits = page.edits;
    if (edits.usedOutsideTrash(person.id)) {
      final left = _book.finalBalance(person.id);
      if (left != 0) {
        final settle = await confirm(
          context,
          edits.explain(const ArchivedOwing()),
          Words.settleArchive,
          body: LoansWords.owingBody(person.name),
          cancel: Words.keep,
        );
        if (!settle || !context.mounted) return;
      }
      if (await edits.settleAndArchive(context, person.id, left)) {
        _nav.back();
      }
      return;
    }
    final trashed = edits.trashedNaming(person.id);
    if (trashed > 0) {
      final ok = await confirm(
        context,
        LoansWords.deleteAsk(person.name),
        Words.delete,
        danger: true,
        body: trashedNamingNote(trashed),
      );
      if (!ok || !context.mounted) return;
      edits.discardTrashedNaming(person.id);
    }
    final undo = edits.removeAccount(person.id);
    if (undo != null && context.mounted) {
      if (trashed == 0) {
        showUndo(context, DoneWords.deleted(person.name), undo);
      } else {
        showNote(context, DoneWords.deleted(person.name));
      }
    }
    _nav.back();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      // The person's balance and dealings, their categories' icons.
      listenable: _book.watch(const {
        BookTopic.entries,
        BookTopic.accounts,
        BookTopic.categories,
      }),
      builder: (context, _) {
        if (!_book.contains(personId)) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _nav.back());
          return const SizedBox.shrink();
        }
        final person = _book.account(personId);
        final balance = _book.balance(person.id);
        final owed = debts.owedBy(person.id);
        final entries = _book.entriesOf(person.id);
        final color = nameColor(person.name);
        final oldest = owed.isEmpty ? null : owed.last.$1;
        final left = {for (final (lent, left) in owed) lent.id: left};
        // Rows built as they come on screen: a person's dealings can be
        // as many as the book holds.
        return HeadedList.lazy(
          padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s8),
          header: CenterHeader(person.name, onBack: _nav.back),
          runs: [
            LineRun.each([
              DebtHero(
                color: color,
                lead: PersonInitial(person.name, size: 60),
                label: balance < 0
                    ? LoansWords.youOweThem(person.name)
                    : LoansWords.owesYou,
                // In the person's own currency (review 41).
                value: _shown.moneyIn(balance.abs(), person.currency),
                lines: [_uncollected(owed.length, oldest)],
                menu: DotsMenu([
                  DotsItem(
                    Glyph.edit,
                    LoansWords.rename,
                    () => _rename(context, person),
                  ),
                  DotsItem(
                    Glyph.trash,
                    // One with dealings is archived (封存), not deleted.
                    entries.isEmpty ? Words.delete : Words.archive,
                    () => _delete(context, person),
                    danger: true,
                  ),
                ]),
              ),
              const SizedBox(height: Space.s3),
              _actions(person, balance, color),
            ]),
            if (owed.isNotEmpty)
              ...debtBoardRuns(
                LoansWords.stillOwed,
                owed.length,
                (i) => _owedRow(owed[i].$1, owed[i].$2, person),
              ),
            ...debtBoardRuns(
              LoansWords.dealings,
              entries.length,
              (i) => _movementRow(entries[i], person, color, left),
            ),
          ],
        );
      },
    );
  }

  /// What is still to collect: nothing, or how many and the oldest's age
  /// (lent today, for how long, or owed from the start).
  String _uncollected(int count, Entry? oldest) {
    if (oldest == null) return LoansWords.nothingToCollect;
    return LoansWords.notCollected(
      countOf(count, CountUnit.entries),
      oldestAge(_book.today, oldest),
    );
  }

  /// 幫忙付 and 收回, side by side; 收回 only while they owe.
  Widget _actions(BookAccount person, int balance, Color color) {
    return Row(
      children: [
        Expanded(
          child: DebtAction(
            glyph: Glyph.add,
            label: LoansWords.payFor,
            color: color,
            onTap: () => _move(person, lend: true),
          ),
        ),
        const SizedBox(width: Space.s3),
        Expanded(
          child: DebtAction(
            glyph: Glyph.check,
            label: LoansWords.collect,
            color: color,
            solid: true,
            onTap: balance > 0 ? () => _move(person, lend: false) : null,
          ),
        ),
      ],
    );
  }

  /// What [e] put on [person]'s account, in the person's currency: for a
  /// sum paid over from another currency, what arrived (review 41), the
  /// scale what is left of it is in.
  int _lent(Entry e, BookAccount person) => _book.effect(e, person.id);

  /// A sum paid for the person and not yet paid back: what it was for,
  /// its day, and how long it has waited, in the person's currency.
  Widget _owedRow(Entry e, int left, BookAccount person) {
    final lent = _lent(e, person);
    // What they owed from the start has no known day, so no day and no
    // days waited (R136-2); nor has a sum dated ahead waited (R136-6).
    final on = TransferDrafts.lentOn(e);
    final day = on == null ? LoansWords.sinceStart : formatMd(on);
    final waited = on == null ? null : daysSince(_book.today, on);
    return QuoteRow(
      // What they owed from the start is no record to open.
      onTap: TransferDrafts.isOpeningOwed(e)
          ? null
          : () => _nav.showEntry(_book.groupLead(e)),
      title: _what(e),
      detail: switch (advanceStatus(amount: lent, left: left)) {
        AdvanceStatus.partlySettled =>
          '$day · '
              '${advanceLook(AdvanceStatus.partlySettled).words} · '
              '${LoansWords.ofAll(_shown.moneyIn(lent, person.currency))}',
        _ => day,
      },
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (waited != null) _DaysTag(waited),
          const SizedBox(width: Space.s3),
          RowFigure(_shown.moneyIn(left, person.currency)),
        ],
      ),
    );
  }

  /// One movement with the person: paid back in green with a minus, paid
  /// for with a ＋; each in the currency of the account it was paid from
  /// (review 41: a sum paid in NT\$ for a person kept in US\$ says NT\$).
  Widget _movementRow(
    Entry e,
    BookAccount person,
    Color color,
    Map<String, int> stillOwed,
  ) {
    final back = e.account == person.id;
    final currency = _book.account(e.account).currency;
    // A sum paid for them says where it stands: 未收回, 部分收回 or
    // 已結清, as the advance rules decide, in the person's currency.
    final status = back
        ? null
        : advanceLook(
            advanceStatus(amount: _lent(e, person), left: stillOwed[e.id] ?? 0),
          );
    return QuoteRow(
      onTap: () => _nav.showEntry(_book.groupLead(e)),
      lead: SquareIcon(
        back ? Glyph.check : Glyph.add,
        back ? AppColors.positive : color,
        size: 40,
      ),
      title: back ? LoansWords.collect : _what(e),
      detail: status == null
          ? formatMd(e.date)
          : '${formatMd(e.date)} · ${status.words}',
      trailing: RowFigure(
        back
            ? '−${_shown.moneyIn(e.amount, currency)}'
            : _shown.moneyIn(e.amount, currency),
        spoken: _shown.spoken(
          back ? -e.amount : e.amount,
          currency: currency,
          sense: AmountSense.plain,
        ),
        color: back ? AppColors.positive : AppColors.ink,
      ),
    );
  }
}

/// How many days a sum has waited: gold after two weeks.
class _DaysTag extends StatelessWidget {
  const _DaysTag(this.days);

  final int days;

  @override
  Widget build(BuildContext context) {
    final long = days > 14;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.s2,
        vertical: Space.s1,
      ),
      decoration: BoxDecoration(
        color: long ? Palette.gold : AppColors.surface,
        borderRadius: BorderRadius.circular(Radii.small),
      ),
      child: Text(
        days == 0 ? LoansWords.today : countOf(days, CountUnit.days),
        textScaler: TextScaler.noScaling,
        style: TextStyle(
          fontSize: TextSize.caption,
          fontWeight: FontWeight.w800,
          color: long ? wordsOn(Palette.gold) : AppColors.muted,
        ),
      ),
    );
  }
}
