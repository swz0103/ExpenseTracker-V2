import 'package:core/foundation_values.dart' show BusinessDate, YearMonth;
import 'package:core/time/utc_days.dart' show dayOf, monthStart;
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

import '../calc/import_file.dart';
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
        const RuleHead('匯出'),
        Findable(
          topic: ImportExportTopics.export,
          child: ColorCard(
            color: SettingsColors.csv,
            label: '匯出 CSV',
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
                        '匯出 CSV',
                        style: TextStyle(
                          fontSize: TextSize.heading,
                          fontWeight: FontWeight.w800,
                          color: deepOf(SettingsColors.csv),
                        ),
                      ),
                      OneLine(
                        '一個月或全部，選好再匯出',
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
        const RuleHead('匯入'),
        CardGrid([
          SettingCard(
            topic: ImportExportTopics.importCsv,
            glyph: Glyph.records,
            color: SettingsColors.importExport,
            title: 'CSV 檔案',
            detail: '別的 App 匯出的',
            onTap: () => importInto(context, book),
          ),
          SettingCard(
            topic: ImportExportTopics.invoices,
            glyph: Glyph.scan,
            color: SettingsColors.invoice,
            title: '電子發票',
            detail: '掃載具或 QR',
            onTap: () => importInto(context, book, invoices: true),
          ),
        ]),
      ],
    );
  }
}

/// How much to export.
enum _Span { month, year, all, custom }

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

  var _span = _Span.month;
  late DateTime _from = monthStart(_today);
  late DateTime _to = _today;

  /// What the sheet reads of the book, as it opens.
  late final ImportBook _book = widget.book.importBook();
  DateTime get _today => _book.today;

  /// The entries [span] covers, oldest first as the ledger keeps them.
  List<Entry> _entries(_Span span) {
    final t = _today;
    // Days, not instants: the entry's, [from]'s and [to]'s own fields.
    bool within(DateTime d, DateTime from, DateTime to) {
      final day = dayOf(d);
      return !day.isBefore(dayOf(from)) && !day.isAfter(dayOf(to));
    }

    // An export takes every entry written, 預定 ones too.
    return switch (span) {
      // Exception to as-of-today: an export.
      _Span.month => _book.inMonth(t.year, t.month),
      _Span.year => [
        // Exception to as-of-today: an export.
        for (final e in _book.entries)
          if (e.date.year == t.year) e,
      ],
      // Exception to as-of-today: an export.
      _Span.all => _book.entries.toList(),
      _Span.custom => [
        // Exception to as-of-today: an export.
        for (final e in _book.entries)
          if (within(e.date, _from, _to)) e,
      ],
    };
  }

  String _name(_Span span) {
    String day(DateTime d) => BusinessDate.of(d).compact;
    final t = _today;
    return switch (span) {
      _Span.month => '記帳本-${YearMonth.of(t)}.csv',
      _Span.year => '記帳本-${t.year}.csv',
      _Span.all => '記帳本-全部.csv',
      _Span.custom => '記帳本-${day(_from)}-${day(_to)}.csv',
    };
  }

  Future<void> _export() async {
    final entries = _entries(_span);
    final text = toCsv(_book.account, entries);
    final what = ' ${countOf(entries.length, CountUnit.entries)}紀錄的 CSV';
    final files = widget.book.reads.files;
    final looks = widget.book.looks;
    final messenger = ScaffoldMessenger.maybeOf(context);
    Navigator.of(context).pop();
    void note(String words) {
      if (messenger != null) showNoteOn(messenger, words);
    }

    if (files == null) {
      await Clipboard.setData(ClipboardData(text: text));
      note('已複製$what');
      return;
    }
    try {
      final saved = await files.exportFile(_name(_span), text);
      if (saved) note('已下載$what');
    } on Object catch (error) {
      // Kept in the app's error log by looks.record (ErrorLog.record).
      looks.record('下載匯出檔', error);
      note(looks.problemNote('下載失敗', error));
    }
  }

  Future<void> _pick({required bool first}) async {
    final picked = await widget.book.looks.pickDate(
      context,
      title: first ? '從哪天' : '到哪天',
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
    String sub(_Span span) => switch (span) {
      _Span.month => '${t.month} 月',
      _Span.year => t.month == 1 ? '1 月' : '1–${t.month} 月',
      _Span.all => '${groupDigits(_book.entries.length)} 筆',
      _Span.custom => '選日期',
    };
    const names = {
      _Span.month: '這個月',
      _Span.year: '今年',
      _Span.all: '全部',
      _Span.custom: '自訂',
    };
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, span) in _Span.values.indexed) ...[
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
              label: '從',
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
              label: '到',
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
    final count = _entries(_span).length;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s5),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(
            child: Text(
              '匯出多少',
              style: TextStyle(
                fontSize: TextSize.heading,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: Space.s4),
          _spans(),
          if (_span == _Span.custom) ...[
            const SizedBox(height: Space.s3),
            _customDays(),
          ],
          const SizedBox(height: Space.s4),
          PanelButton(
            '匯出 ${groupDigits(count)} 筆',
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
