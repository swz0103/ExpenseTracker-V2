import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:shell/book.dart';

import '../calc/report_period.dart';
import 'report_book.dart';
import 'reports.dart';

/// The entries of [period] spent under the category [name], in a sheet;
/// each opens.
Future<void> showSpentUnder(
  BuildContext context, {
  required ReportBook book,
  required ShellNav nav,
  required String name,
  required ReportPeriod period,
}) {
  final (entries, total) = reportSpentUnder(book, name, period);
  return showSheet<void>(
    context,
    (context) => ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.75,
      ),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(Space.s4, 0, Space.s4, Space.s4),
        children: [
          Text(
            name,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: TextSize.heading,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            '${period.title} · ${countOf(entries.length, CountUnit.entries)} · ${book.money(total)}',
            textAlign: TextAlign.center,
            style: mutedSmall,
          ),
          const SizedBox(height: Space.s3),
          GroupBox(
            // None: a row's 編輯 and 刪除 reach the card's edges.
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final e in entries)
                  book.looks.entryRow(
                    book.view,
                    e,
                    onOpen: (entry) {
                      Navigator.of(context).pop();
                      nav.showEntry(entry);
                    },
                    divider: !identical(e, entries.last),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
