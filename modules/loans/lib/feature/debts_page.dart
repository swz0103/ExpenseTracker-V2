import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/display/shown.dart';
import 'package:design/glyphs.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';
import 'package:flutter/material.dart';
import 'package:shell/book.dart';

import '../calc/advance.dart';
import '../model/debts_reads.dart';
import '../model/words.dart';
import 'debts_loan_card.dart';

/// The first letter of a name, for its circle.
String _initial(String name) {
  final runes = name.trim().runes;
  return runes.isEmpty ? '?' : String.fromCharCode(runes.first);
}

/// The module's pages, by key: 代墊與借貸 itself, and the page of one
/// person paid for or one loan, which returns to it.
abstract final class LoansPages {
  static const debts = PageKey('loans.debts');
  static const account = PageKey('loans.account');
}

/// 代墊與借貸: money paid for people and loans, kept apart from 我的帳戶
/// as investments are. On top, both ways apart (別人欠你 | 你還欠: a small
/// sum lent and a mortgage do not add up to anything); then a square for
/// each person, and a card for each loan with how much is paid as a ring.
class DebtsPage extends StatelessWidget {
  const DebtsPage({super.key, required this.page, required this.debts});

  final PageContext page;
  final DebtsReads debts;

  @override
  Widget build(BuildContext context) {
    final book = page.book;
    final nav = page.nav;
    return ListenableBuilder(
      // Balances of people and loans, foreign ones valued at the rates.
      listenable: book.watch(const {
        BookTopic.entries,
        BookTopic.accounts,
        BookTopic.market,
      }),
      builder: (context, _) {
        final people = [for (final id in debts.peopleOwing()) book.account(id)];
        final loans = [for (final id in debts.openLoans()) book.account(id)];
        // In NT$: people and loans kept in other currencies at home.
        final lent = debts.owedByPeople();
        final borrowed = debts.owedOnLoans();
        final shown = Shown(book.amountsHidden);
        return HeadedList(
          padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s8),
          header: CenterHeader(
            LoansWords.title,
            onBack: nav.back,
            actions: [
              HeaderButton(
                glyph: Glyph.add,
                label: LoansWords.addLoan,
                onTap: () => page.edits.addLoan(context),
              ),
            ],
          ),
          children: [
            _BothWays(
              shown: shown,
              lent: lent,
              people: people.where((p) => debts.owedFrom(p.id) > 0).length,
              borrowed: borrowed,
              loans: loans.length,
            ),
            const RuleHead(Words.lend),
            if (people.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: Space.s1,
                  vertical: Space.s2,
                ),
                child: Text(LoansWords.noPeopleYet, style: mutedSmall),
              )
            else
              CardGrid(columns: 3, gap: 10, [
                for (final person in people)
                  _PersonSquare(
                    book: book,
                    debts: debts,
                    person: person,
                    onTap: () => nav.open(LoansPages.account, id: person.id),
                  ),
              ]),
            const RuleHead(LoansWords.loans),
            if (loans.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: Space.s1,
                  vertical: Space.s2,
                ),
                child: Text(LoansWords.noLoansYet, style: mutedSmall),
              ),
            for (final loan in loans)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.s2),
                child: DebtLoanCard(
                  shown: shown,
                  debts: debts,
                  loan: loan,
                  onTap: () => nav.open(LoansPages.account, id: loan.id),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// 別人欠你 | 你還欠 on the page's main card, a thin rule between.
class _BothWays extends StatelessWidget {
  const _BothWays({
    required this.shown,
    required this.lent,
    required this.people,
    required this.borrowed,
    required this.loans,
  });

  final Shown shown;
  final int lent;
  final int people;
  final int borrowed;
  final int loans;

  @override
  Widget build(BuildContext context) {
    Widget half(String label, String value, String sub, Color color) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: TextSize.small,
            fontWeight: FontWeight.w700,
            color: AppColors.muted,
          ),
        ),
        // Both figures in full on a line of the same height, so the two
        // halves stay level even when one shrinks to fit.
        SizedBox(
          height: TextSize.figure * 1.4,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: TextSize.figure,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ),
        ),
        Text(sub, style: mutedSmall),
      ],
    );
    return HeroCard(
      padding: const EdgeInsets.fromLTRB(
        Space.s5,
        Space.s4,
        Space.s5,
        Space.s4,
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            Expanded(
              child: half(
                LoansWords.owedToYou,
                shown.money(lent),
                countOf(people, CountUnit.people),
                lent > 0 ? AppColors.positive : AppColors.ink,
              ),
            ),
            const VerticalDivider(width: 32, color: AppColors.accentRule),
            Expanded(
              child: half(
                LoansWords.youOwe,
                shown.money(borrowed),
                LoansWords.loanCount(countOf(loans, CountUnit.entries)),
                AppColors.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The first letter of a name in a solid circle of its colour.
class PersonInitial extends StatelessWidget {
  const PersonInitial(this.name, {super.key, this.size = 46});

  final String name;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: nameColor(name), shape: BoxShape.circle),
    alignment: Alignment.center,
    child: Text(
      _initial(name),
      textScaler: TextScaler.noScaling,
      style: TextStyle(
        fontSize: size * 0.42,
        fontWeight: FontWeight.w800,
        color: wordsOn(nameColor(name)),
      ),
    ),
  );
}

/// A person paid for: their initial, name, what they owe and how long
/// the oldest of it has waited, on their colour's tint.
class _PersonSquare extends StatelessWidget {
  const _PersonSquare({
    required this.book,
    required this.debts,
    required this.person,
    required this.onTap,
  });

  final BookView book;
  final DebtsReads debts;
  final BookAccount person;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final owed = debts.owedBy(person.id);
    final oldest = owed.isEmpty ? null : owed.last.$1.date;
    final color = nameColor(person.name);
    final ink = deepOf(color);
    // In the person's own currency (review 41): US\$125 is not 12,500.
    final amount = Shown(book.amountsHidden)
        .moneyIn(debts.owedFrom(person.id), person.currency);
    final age = oldest == null
        ? LoansWords.nothingOwed
        : LoansWords.oldest(
            countOf(daysSince(book.today, oldest), CountUnit.days),
          );
    return ColorCard(
      color: color,
      radius: Radii.largeIncreased,
      onTap: onTap,
      // Read from the name on, not the initial on the round mark.
      label: LoansWords.personSaid(person.name, amount, age),
      padding: const EdgeInsets.fromLTRB(
        Space.s2,
        Space.s4,
        Space.s2,
        Space.s3,
      ),
      child: Column(
        children: [
          PersonInitial(person.name),
          const SizedBox(height: Space.s2),
          Text(
            person.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: TextSize.body,
              fontWeight: FontWeight.w800,
              color: ink,
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              amount,
              style: const TextStyle(
                fontSize: TextSize.heading,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Text(
            age,
            maxLines: 1,
            style: TextStyle(fontSize: TextSize.caption, color: ink),
          ),
        ],
      ),
    );
  }
}

/// A big card in [color]: [lead] on the left, then a small label, the
/// figure and a line, with the ⋯ menu in the corner.
class DebtHero extends StatelessWidget {
  const DebtHero({
    super.key,
    required this.color,
    required this.lead,
    required this.label,
    required this.value,
    required this.lines,
    required this.menu,
  });

  final Color color;
  final Widget lead;
  final String label;
  final String value;
  final List<String> lines;
  final Widget menu;

  @override
  Widget build(BuildContext context) {
    final ink = deepOf(color);
    return Container(
      padding: const EdgeInsets.fromLTRB(
        Space.s4,
        Space.s4,
        Space.s3,
        Space.s4,
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Radii.extraLarge),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [tintOf(color, 0.4), tintOf(color, 0.2)],
        ),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final words = _HeroWords(
            label: label,
            value: value,
            lines: lines,
            ink: ink,
          );
          // Large text on a narrow phone: the words go under the mark,
          // where the figure has the whole width.
          final grow = textGrowth(context);
          if (box.maxWidth / grow < 230) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [lead, const Spacer(), menu],
                ),
                const SizedBox(height: Space.s2),
                words,
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              lead,
              const SizedBox(width: Space.s4),
              Expanded(child: words),
              menu,
            ],
          );
        },
      ),
    );
  }
}

/// The words of [DebtHero]: [label] over the large [value], then each
/// of [lines], in [ink].
class _HeroWords extends StatelessWidget {
  const _HeroWords({
    required this.label,
    required this.value,
    required this.lines,
    required this.ink,
  });

  final String label;
  final String value;
  final List<String> lines;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: TextSize.small,
            fontWeight: FontWeight.w700,
            color: ink,
          ),
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: const TextStyle(
              fontSize: TextSize.big,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        for (final line in lines)
          OneLine(
            line,
            style: TextStyle(
              fontSize: TextSize.small,
              fontWeight: FontWeight.w700,
              color: ink,
            ),
          ),
      ],
    );
  }
}

/// A wide button with an icon: tinted, or solid in [color] when [solid].
class DebtAction extends StatelessWidget {
  const DebtAction({
    super.key,
    required this.glyph,
    required this.label,
    required this.color,
    required this.onTap,
    this.solid = false,
  });

  final Glyph glyph;
  final String label;
  final Color color;
  final VoidCallback? onTap;
  final bool solid;

  @override
  Widget build(BuildContext context) {
    final ink = solid ? chosenInk(color) : deepOf(color);
    return Material(
      color: solid ? chosenFill(color) : tintOf(color, 0.2),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.large),
        side: solid ? chosenEdge(color) : BorderSide.none,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(Radii.large),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 54),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              GlyphIcon(glyph, size: 18, color: ink, tinted: false),
              const SizedBox(width: Space.s2),
              Text(
                label,
                style: TextStyle(
                  fontSize: TextSize.title,
                  fontWeight: FontWeight.w800,
                  color: ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A small heading over a grey board of [count] rows, each [row] built
/// as it comes on screen on a slice of the board, or a line when it is
/// empty: lines of a lazy [HeadedList].
List<LineRun> debtBoardRuns(
  String title,
  int count,
  Widget Function(int i) row, {
  String empty = LoansWords.noRecords,
}) => [
  LineRun.one(RuleHead(title)),
  if (count == 0)
    LineRun.one(
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.s1),
        child: Text(empty, style: mutedSmall),
      ),
    )
  else
    LineRun(
      count,
      (i) => QuoteSlice(first: i == 0, last: i == count - 1, child: row(i)),
    ),
];
