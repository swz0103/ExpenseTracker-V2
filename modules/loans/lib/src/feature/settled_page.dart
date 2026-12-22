import 'package:design/design_system.dart';
import 'package:design/display/date.dart';
import 'package:design/spacing.dart';
import 'package:flutter/material.dart';
import 'package:shell/book.dart';

import '../model/debts_reads.dart';
import '../model/words.dart';
import 'debts_page.dart' show LoansPages, isSettled;
import 'person_row.dart';

/// The people paid for who owe nothing now, kept off 代墊與借貸 so it
/// lists only what is still to collect: each with the day of their last
/// dealing, opening the page of all of them.
class SettledPage extends StatelessWidget {
  const SettledPage({super.key, required this.page, required this.debts});

  final PageContext page;
  final DebtsReads debts;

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
        return HeadedList.lazy(
          padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s8),
          header: CenterHeader(AdvanceWords.settled, onBack: page.nav.back),
          runs: [
            if (people.isEmpty)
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
          ],
        );
      },
    );
  }
}
