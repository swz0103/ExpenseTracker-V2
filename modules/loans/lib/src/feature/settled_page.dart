import 'package:design/design_system.dart';
import 'package:design/display/date.dart';
import 'package:design/spacing.dart';
import 'package:design/words/done_messages.dart';
import 'package:design/words/words.dart';
import 'package:flutter/material.dart';
import 'package:ledger_entries/model.dart' show AccountKind;
import 'package:shell/book.dart';

import '../model/debts_reads.dart';
import '../model/words.dart';
import 'debts_page.dart' show LoansPages, isSettled;
import 'person_row.dart';

/// The people paid for who owe nothing now, kept off 代墊與借貸 so it
/// lists only what is still to collect: each with the day of their last
/// dealing, opening the page of all of them. Under them the people and
/// loans put away (封存), which no other page lists, with 恢復.
class SettledPage extends StatelessWidget {
  const SettledPage({super.key, required this.page, required this.debts});

  final PageContext page;
  final DebtsReads debts;

  bool _isLoan(String id) => page.book.account(id).kind == AccountKind.loan;

  /// Back among the people or the loans, told with 復原.
  void _bringBack(BuildContext context, String id, String name) {
    final undo = page.edits.unarchive(id);
    if (undo != null) showUndo(context, DoneWords.unarchived(name), undo);
  }

  @override
  Widget build(BuildContext context) {
    final book = page.book;
    return ListenableBuilder(
      listenable: book.watch(const {BookTopic.entries, BookTopic.accounts}),
      builder: (context, _) {
        final people = [
          for (final id in debts.peopleOwing())
            if (isSettled(book, id)) id,
        ];
        final archived = debts.archived();
        return HeadedList.lazy(
          padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s8),
          header: CenterHeader(AdvanceWords.settled, onBack: page.nav.back),
          runs: [
            if (people.isEmpty && archived.isEmpty)
              LineRun.one(const EmptyState.inline(LoansWords.noneSettled)),
            LineRun(people.length, (i) {
              final id = people[i];
              final last = book.entriesOf(id).firstOrNull?.date;
              final said = last == null
                  ? LoansWords.noRecords
                  : LoansWords.lastDealing(formatDay(last, today: book.today));
              return Padding(
                padding: const EdgeInsets.only(top: Space.s2),
                child: PersonRow(
                  name: book.account(id).name,
                  lines: [said],
                  spoken: [said],
                  onTap: () => page.nav.open(LoansPages.account, id: id),
                ),
              );
            }),
            if (archived.isNotEmpty)
              LineRun.one(const SectionTitle(Words.archivedHead)),
            LineRun(archived.length, (i) {
              final name = book.account(archived[i]).name;
              final kind = _isLoan(archived[i]) ? LoansWords.loans : Words.lend;
              return Padding(
                padding: const EdgeInsets.only(top: Space.s2),
                child: PersonRow(
                  name: name,
                  lines: [kind],
                  spoken: [kind],
                  action: (
                    word: Words.unarchive,
                    spoken: LoansWords.bringBack(name),
                    onTap: () => _bringBack(context, archived[i], name),
                  ),
                ),
              );
            }),
          ],
        );
      },
    );
  }
}
