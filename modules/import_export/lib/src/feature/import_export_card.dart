import 'package:core/foundation_values.dart' show BusinessDate, YearMonth;
import 'package:core/time/utc_days.dart' show monthStart;
import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/display/date.dart';
import 'package:design/findable.dart';
import 'package:design/glyphs.dart';
import 'package:design/settings_colors.dart';
import 'package:design/shape.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ledger_entries/model.dart';

import '../calc/export_file.dart';
import '../model/import_book.dart';
import '../model/words.dart';
import 'import_looks.dart';
import 'import_page.dart';

/// 匯入與匯出: 匯出 CSV across the page, which asks how much (this month,
/// this year, everything, or from one day to another); under 匯入, a CSV
/// file and the e-invoices of a carrier. CSV carries entries only, not a
/// whole book: backups are restored in 備份與還原.
class ImportExportSection extends StatelessWidget {
  const ImportExportSection({super.key, required this.book});

  /// The book, whose files (`ImportReads.files`) are saved and read;
  /// without them exports are copied instead.
  final ImportExportBook book;

  // What search finds here (N8): each topic marks its card.
  static const topics = [
    ImportExportTopics.export,
    ImportExportTopics.importCsv,
    ImportExportTopics.invoices,
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const RuleHead(ExportWords.exportHead),
        Findable(
          topic: ImportExportTopics.export,
          child: ColorCard(
            color: SettingsColors.csv,
            label: ExportWords.exportCsv,
            onTap: () =>
                showSheet<void>(context, (_) => _ExportSheet(book: book)),
            child: Row(
              children: [
                const SquareIcon(
                  Glyph.upload,
                  SettingsColors.csv,
                  size: IconTile.large,
                ),
                const SizedBox(width: Space.s4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ExportWords.exportCsv,
                        style: TextStyle(
                          fontSize: TextSize.heading,
                          fontWeight: FontWeight.w800,
                          color: deepOf(SettingsColors.csv),
                        ),
                      ),
                      OneLine(
                        ExportWords.exportHint,
                        style: TextStyle(
                          fontSize: TextSize.small,
                          color: deepOf(SettingsColors.csv),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const RuleHead(ExportWords.importHead),
        CardGrid([
          SettingCard(
            topic: ImportExportTopics.importCsv,
            glyph: Glyph.records,
            color: SettingsColors.importExport,
            title: ExportWords.csvFile,
            detail: ExportWords.csvFileDetail,
            onTap: () => importInto(context, book),
          ),
          SettingCard(
            topic: ImportExportTopics.invoices,
            glyph: Glyph.scan,
            color: SettingsColors.invoice,
            title: ExportWords.invoices,
            detail: ExportWords.invoicesDetail,
            onTap: () => importInto(context, book, invoices: true),
          ),
        ]),
      ],
    );
  }
}

/// 匯出多少: four choices in a row; 自訂 adds a strip with the first and
/// last day, each tapped to change; then 匯出 N 筆.
class _ExportSheet extends StatefulWidget {
  const _ExportSheet({required this.book});

  final ImportExportBook book;

  @override
  State<_ExportSheet> createState() => _ExportSheetState();
}

class _ExportSheetState extends State<_ExportSheet> {
  /// The colour of CSV across the sheet.
  static const _color = SettingsColors.csv;

  var _span = ExportSpan.month;
  late DateTime _from = monthStart(_today);
  late DateTime _to = _today;

  /// What the sheet reads of the book, as it opens.
  late final ImportBook _book = widget.book.importBook();
  DateTime get _today => _book.today;

  /// The entries [span] covers ([exportEntries]): gathered only to export.
  List<Entry> _entries(ExportSpan span) =>
      exportEntries(_book, span, today: _today, from: _from, to: _to);

  /// How many entries [span] covers ([exportCount]): counted on each
  /// build, none gathered (review 101, R101-10).
  int _count(ExportSpan span) =>
      exportCount(_book, span, today: _today, from: _from, to: _to);

  String _name(ExportSpan span) {
    String day(DateTime d) => BusinessDate.of(d).compact;
    final t = _today;
    return switch (span) {
      ExportSpan.month => ExportWords.fileName('${YearMonth.of(t)}'),
      ExportSpan.year => ExportWords.fileName('${t.year}'),
      ExportSpan.all => ExportWords.fileName(ExportWords.all),
      ExportSpan.custom => ExportWords.fileName('${day(_from)}-${day(_to)}'),
    };
  }

  /// Writes the file apart ([ImportLooks.writeApart]): the sheet closes
  /// at once, and only the entries and their accounts are taken from the
  /// book on the screen's isolate (review 86, R86-1).
  Future<void> _export() async {
    final entries = _entries(_span);
    final name = _name(_span);
    final what = ExportWords.what(countOf(entries.length, CountUnit.entries));
    final files = widget.book.reads.files;
    final looks = widget.book.looks;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final export = exportOf(_book, entries);
    void note(String words) {
      if (messenger != null) showNoteOn(messenger, words);
    }

    if (files == null) {
      // The clipboard, as on the web: written and copied here, in the tap
      // itself, before any wait, as a browser lets a page copy only within
      // the person's gesture (review 100, R100-4). The web writes the file
      // on this isolate either way.
      Future<void> copy() async {
        try {
          await Clipboard.setData(ClipboardData(text: writeExport(export)));
          note(ExportWords.copied(what));
        } on Object catch (error, stack) {
          // Kept in the app's error log by looks.record (ErrorLog.record).
          looks.record(exportCopyStep, error, stack);
          note(looks.problemNote(exportCopyFailedWords, error));
        }
      }

      // Called before the sheet closes: it writes and asks the clipboard
      // before its first wait.
      final copied = copy();
      Navigator.of(context).pop();
      await copied;
      return;
    }
    Navigator.of(context).pop();
    // The sheet is closed: whatever fails from here on, the writing apart
    // or the saving, is told (review 91, R91-1).
    try {
      final text = await looks.writeApart(export);
      final saved = await files.exportFile(name, text);
      if (saved) note(ExportWords.downloaded(what));
    } on Object catch (error, stack) {
      // Kept in the app's error log by looks.record (ErrorLog.record).
      looks.record(exportDownloadStep, error, stack);
      note(looks.problemNote(exportFailedWords, error));
    }
  }

  Future<void> _pick({required bool first}) async {
    final picked = await widget.book.looks.pickDate(
      context,
      title: first ? ExportWords.fromWhen : ExportWords.toWhen,
      selected: first ? _from : _to,
      latest: _today,
      today: _today,
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (first) {
        _from = picked;
        if (_to.isBefore(_from)) _to = _from;
      } else {
        _to = picked;
        if (_from.isAfter(_to)) _from = _to;
      }
    });
  }

  /// 這個月, 今年, 全部 and 自訂 side by side, each with what it covers.
  Widget _spans() {
    final t = _today;
    String sub(ExportSpan span) => switch (span) {
      ExportSpan.month => ExportWords.month(t.month),
      ExportSpan.year => ExportWords.yearTo(t.month),
      ExportSpan.all => ExportWords.entries(
        groupDigits(_count(ExportSpan.all)),
      ),
      ExportSpan.custom => ExportWords.pickDays,
    };
    const names = {
      ExportSpan.month: ExportWords.thisMonth,
      ExportSpan.year: ExportWords.thisYear,
      ExportSpan.all: ExportWords.all,
      ExportSpan.custom: ExportWords.custom,
    };
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, span) in ExportSpan.values.indexed) ...[
            if (i > 0) const SizedBox(width: Space.s2),
            Expanded(
              child: _SpanChoice(
                label: names[span]!,
                sub: sub(span),
                chosen: span == _span,
                color: _color,
                onTap: () => setState(() => _span = span),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// 從 and 到 of a span of 自訂, with an arrow between them.
  Widget _customDays() {
    return Container(
      decoration: BoxDecoration(
        color: tintOf(_color, 0.16),
        borderRadius: BorderRadius.circular(Radii.large),
      ),
      child: Row(
        children: [
          Expanded(
            child: _DayEnd(
              label: ExportWords.from,
              day: _from,
              color: _color,
              onTap: () => _pick(first: true),
            ),
          ),
          Container(
            width: 36,
            height: 36,
            decoration: const BoxDecoration(
              color: _color,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: GlyphIcon(
              Glyph.arrow,
              size: 18,
              color: wordsOn(_color),
              tinted: false,
            ),
          ),
          Expanded(
            child: _DayEnd(
              label: ExportWords.to,
              day: _to,
              color: _color,
              onTap: () => _pick(first: false),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final count = _count(_span);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s5),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(
            child: Text(
              ExportWords.howMuch,
              style: TextStyle(
                fontSize: TextSize.heading,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: Space.s4),
          _spans(),
          if (_span == ExportSpan.custom) ...[
            const SizedBox(height: Space.s3),
            _customDays(),
          ],
          const SizedBox(height: Space.s4),
          PanelButton(
            ExportWords.export(groupDigits(count)),
            color: _color,
            onTap: count == 0 ? null : _export,
          ),
        ],
      ),
    );
  }
}

class _SpanChoice extends StatelessWidget {
  const _SpanChoice({
    required this.label,
    required this.sub,
    required this.chosen,
    required this.color,
    required this.onTap,
  });

  final String label;
  final String sub;
  final bool chosen;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = chosen ? chosenInk(color) : deepOf(color);
    return Semantics(
      selected: chosen,
      child: Material(
        color: chosen ? chosenFill(color) : tintOf(color, 0.16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.large),
          side: chosen ? chosenEdge(color) : BorderSide.none,
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.large),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: Controls.field),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                vertical: Space.s2,
                horizontal: Space.s1,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: TextSize.title,
                      fontWeight: FontWeight.w800,
                      color: ink,
                    ),
                  ),
                  Text(
                    sub,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: TextSize.caption, color: ink),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One end of the custom range: 從 over the date over the weekday.
class _DayEnd extends StatelessWidget {
  const _DayEnd({
    required this.label,
    required this.day,
    required this.color,
    required this.onTap,
  });

  final String label;
  final DateTime day;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = deepOf(color);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(Radii.large),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.s3),
        child: Column(
          children: [
            Text(
              label,
              style: TextStyle(fontSize: TextSize.caption, color: ink),
            ),
            Text(
              formatYMd(day),
              style: TextStyle(
                fontSize: TextSize.heading,
                fontWeight: FontWeight.w800,
                color: ink,
              ),
            ),
            Text(
              formatE(day),
              style: TextStyle(fontSize: TextSize.caption, color: ink),
            ),
          ],
        ),
      ),
    );
  }
}
