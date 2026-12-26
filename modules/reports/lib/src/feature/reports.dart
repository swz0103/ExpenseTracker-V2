import 'package:flutter/material.dart';

import 'package:design/design_system.dart';

import 'report_book.dart';

import 'package:ledger_entries/model.dart' show Entry;
import 'package:shell/book.dart';

import '../calc/report.dart';
import '../calc/report_period.dart';

import '../model/words.dart';
import 'reports_page_state.dart';

/// 財務報表: any stretch of time, not only a month. A month, quarter, year
/// or chosen range: what was left, how income and spending went stretch
/// by stretch, net worth, what the spending was made of against the same
/// time a year before, where it went and under which tags.
class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key, required this.book, required this.nav});

  final ReportBook book;
  final ShellNav nav;

  @override
  State<ReportsPage> createState() => ReportsPageState();
}

/// The report of [period] as of [today] from the parts of [source] it
/// reads.
Report reportOf(ReportSource source, ReportPeriod period, DateTime today) =>
    Report.of(period, source: source, today: today);

/// The period's 預定 entries, apart from its sums: how many and what they
/// will spend once their days come (D25); null when it has none.
Widget? reportPlannedRow(ReportBook book, Report report) =>
    report.planned.isEmpty
    ? null
    : TitleRow(
        ReportWords.planned(
          report.planned.length,
          book.money(report.plannedSpending),
        ),
      );

/// The entries of [period] spent under [name] by today, and how much of
/// them was ([Report.spentUnder]).
(List<Entry>, int) reportSpentUnder(
  ReportBook book,
  String name,
  ReportPeriod period,
) => Report.spentUnder(name, book.reads, period, book.view.today);
