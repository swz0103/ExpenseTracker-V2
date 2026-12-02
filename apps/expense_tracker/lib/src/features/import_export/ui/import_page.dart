import 'package:domain/data_exchange.dart'
    show FileText, TextRead, TextUnreadable;
import 'package:design/sizes.dart';
import 'package:flutter/material.dart';

import '../../../core/messages/amount_messages.dart' show boardTooOldWords;

import 'package:flutter/services.dart';

import 'package:design/display/amount.dart';

import '../../accounts/forms/account_editor.dart';
import '../../../core/widgets/entry_tile.dart';
import '../../../core/widgets/pickers.dart';
import '../../../core/widgets/problem_note.dart';

import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';

import '../../../core/platform/picked_file.dart';

import 'package:ledger_import_export/calc/import_file.dart';
import 'package:ledger_import_export/model/words.dart';

import '../model/ledger_imports.dart';
import 'import_read_notes.dart';
import '../../../core/ledger/ledger.dart';

import 'package:design/words/done_messages.dart';

import '../../../core/widgets/shown_amounts.dart';
import '../../../core/diagnostics/error_log.dart';

import 'package:design/display/date.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';

/// The colours of the two imports, as on 匯入與匯出.
const _csvColor = Palette.periwinkle;
const _invoiceColor = Palette.gold;

/// Opens the import page: CSV lines, or the e-invoice export when
/// [invoices] is set, pasted in or read from a file, and added to
/// [ledger]. [readFile] lets the person choose a file; without it only
/// pasting is offered.
Future<void> importInto(
  BuildContext context,
  Ledger ledger, {
  bool invoices = false,
  Future<FileText?> Function()? readFile,
}) async {
  if (!await ensureAccount(context, ledger) || !context.mounted) return;
  await openFullScreen<void>(
    context,
    (_) => _ImportPage(ledger: ledger, invoices: invoices, readFile: readFile),
  );
}

/// 匯入: first two big squares, 貼上 and 選檔案, with an example and one
/// line on what is read. Once something is read: the main card (how many,
/// their total, 略過 N 行 ⓘ listing why), one strip for the account, the
/// accounts and categories that will be added in gold, each entry under
/// its day with a tick, and 匯入 N 筆 fixed at the bottom.
class _ImportPage extends StatefulWidget {
  const _ImportPage({
    required this.ledger,
    required this.invoices,
    required this.readFile,
  });

  final Ledger ledger;
  final bool invoices;
  final Future<FileText?> Function()? readFile;

  @override
  State<_ImportPage> createState() => _ImportPageState();
}

class _ImportPageState extends State<_ImportPage> {
  var _text = '';
  late var _account = _first();
  Import? _found;

  /// How the person chose to read the file's 支出 in the preview (review
  /// 70, 2); null for the way found from its lines.
  SpendingSigns? _signs;

  /// The places in what was read of the lines unticked, left out of the
  /// import. The lines the person decides on (D147) start here.
  final _left = <int>{};

  /// The places of [_left] D147 unticked on the latest read, the person
  /// not having touched them since: a flip of the reading drops them, as
  /// its lines are flagged anew (review 80, 5).
  final _leftAsDoubtful = <int>{};

  /// The lines decided on (D147), by entry id, booked as spending.
  final _otherWay = <String>{};

  Color get _color => widget.invoices ? _invoiceColor : _csvColor;

  String _first() {
    final open = widget.ledger.accounts.open;
    if (!widget.invoices) return open.first.id;
    final home = [
      for (final a in open)
        if (a.currency == homeCode) a,
    ];
    for (final a in home) {
      if (a.kind == AccountKind.card) return a.id;
    }
    return (home.isEmpty ? open : home).first.id;
  }

  /// Which read is the latest: one finished after a later one began is
  /// not shown.
  var _reading = 0;

  /// Reads [_text] again; [keepLeft] keeps the lines the person unticked,
  /// as a flip of the reading does (the same rows, read the other way:
  /// review 73 #5).
  Future<void> _read({bool keepLeft = false}) async {
    final ledger = widget.ledger;
    final reading = ++_reading;
    final found = widget.invoices
        ? importInvoices(importBookOf(ledger), _text, account: _account)
        : await importCsvApart(
            importBookOf(ledger),
            _text,
            fallback: _account,
            signs: _signs,
            apart: readApart,
            due: sliceDue(),
          );
    if (!mounted || reading != _reading) return;
    setState(() {
      if (keepLeft) {
        _left.removeAll(_leftAsDoubtful);
      } else {
        _left.clear();
      }
      _leftAsDoubtful.clear();
      _otherWay.clear();
      for (final (i, e) in found.entries.indexed) {
        if (found.doubtful.containsKey(e.id) && _left.add(i)) {
          _leftAsDoubtful.add(i);
        }
      }
      _found = found;
    });
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (!mounted) return;
    if (text == null || text.trim().isEmpty) {
      showNote(context, '剪貼簿是空的');
      return;
    }
    _text = text;
    _signs = null;
    await _read();
  }

  /// Reads a file the person chooses.
  Future<void> _pickFile(Future<FileText?> Function() readFile) async {
    final FileText? read;
    try {
      read = await readFile();
    } on Object catch (error) {
      ErrorLog.instance.record('讀取匯入檔', error);
      if (mounted) {
        showNote(
          context,
          // Over the import's cap: not copied in, so not read (review 60).
          error is PickedFileTooLarge
              ? importFileTooLargeWords(error.maxBytes)
              : importUnreadableFileWords,
        );
      }
      return;
    }
    if (read == null || !mounted) return;
    switch (read) {
      case TextUnreadable():
        showNote(context, importUnreadableFileWords);
      case TextRead(:final text):
        _text = text;
        _signs = null;
        await _read();
    }
  }

  Future<void> _pickAccount() async {
    final ledger = widget.ledger;
    final picked = await pickOption<String>(
      context,
      title: widget.invoices ? '用哪個帳戶付款' : '沒填帳戶時記到',
      selected: _account,
      columns: 3,
      // Invoices are in NT$: only accounts in it can pay them.
      options: accountOptions(
        ledger,
        currency: widget.invoices ? homeCode : null,
      ),
    );
    if (picked == null || !mounted) return;
    _account = picked;
    await _read();
  }

  /// What is ticked of what was read.
  Import? get _chosen {
    // Each line the person decides on read the way chosen (D147).
    final found = _found?.readOtherWay(_otherWay);
    if (found == null) return null;
    return found.only({
      for (var i = 0; i < found.entries.length; i++)
        if (!_left.contains(i)) i,
    });
  }

  void _add() {
    final chosen = _chosen;
    if (chosen == null || chosen.entries.isEmpty) return;
    // What the ledger refuses, such as a sale of shares not held by then,
    // is said here and nothing is added.
    late final Undo undo;
    if (!refusalShown(
      context,
      () => undo = addImport(widget.ledger.entryCommands, chosen),
    )) {
      return;
    }
    // Told with 復原, which takes the import back, not asked first (D82).
    showUndo(context, DoneWords.imported(chosen.entries.length), undo);
    Navigator.of(context).pop();
  }

  void _toggle(int index) => setState(() {
    _leftAsDoubtful.remove(index);
    if (!_left.remove(index)) _left.add(index);
  });

  /// Books the line of [id] the other way, and ticks it (D147).
  void _flipLine(String id, int index) => setState(() {
    if (!_otherWay.remove(id)) _otherWay.add(id);
    _left.remove(index);
    _leftAsDoubtful.remove(index);
  });

  void _skipped(Import found) => showSkippedLines(context, found, _color);

  @override
  Widget build(BuildContext context) {
    final found = _found;
    final title = widget.invoices ? '匯入電子發票' : '匯入 CSV';
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.s5),
              child: CenterHeader(
                title,
                onBack: () => Navigator.of(context).pop(),
              ),
            ),
            Expanded(child: found == null ? _start() : _preview(found)),
            if (found != null) _bottom(),
          ],
        ),
      ),
    );
  }

  /// Before anything is read: 貼上 and 選檔案, an example and a line.
  Widget _start() {
    final readFile = widget.readFile;
    final color = _color;
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        Space.s5,
        Space.s1,
        Space.s5,
        Space.s6,
      ),
      children: [
        CardGrid([
          _BigChoice(
            glyph: Glyph.clipboard,
            label: '貼上',
            color: color,
            onTap: _paste,
          ),
          if (readFile != null)
            _BigChoice(
              glyph: Glyph.records,
              label: '選檔案',
              color: color,
              onTap: () => _pickFile(readFile),
            ),
        ]),
        const RuleHead('範例'),
        Container(
          padding: const EdgeInsets.all(Space.s4),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(Radii.large),
          ),
          child: Text(
            widget.invoices
                ? 'M|手機條碼|…|2026/11/03|…|全聯|AB12345678|268|開立\n'
                      'D|AB12345678|1|鮮奶 2 瓶'
                : '日期,類型,金額,帳戶,分類,商家\n'
                      '2026-11-03,支出,268,現金,飲食,全聯',
            style: const TextStyle(fontSize: TextSize.small, height: 1.5),
          ),
        ),
        const SizedBox(height: Space.s3),
        Text(
          widget.invoices ? importInvoicesHint : importCsvHint,
          style: mutedSmall,
        ),
      ],
    );
  }

  /// What was read: the main card, the account, what will be added, and
  /// each entry under its day, the latest first.
  Widget _preview(Import found) {
    final chosen = _chosen!;
    final shown = found.readOtherWay(_otherWay);
    final days = groupByDay(
      shown.entries.indexed,
      (indexed) => indexed.$2.date,
    ).entries.toList()..sort((a, b) => b.key.compareTo(a.key));
    final added = [
      for (final a in chosen.accounts) a.name,
      for (final c in chosen.categories) c.name,
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        Space.s5,
        Space.s1,
        Space.s5,
        Space.s6,
      ),
      children: [
        _summary(
          found,
          chosen.totals((id) => widget.ledger.account(id).currency),
        ),
        // A caption under the card: how the file's 支出 were read (D139).
        // A tap reads them the other way and reads the file again.
        if (found.signsWords case final s?)
          SpendingSignsCaption(
            found.signs,
            s,
            color: _color,
            onFlip: () {
              _signs = found.signs.flipped;
              _read(keepLeft: true);
            },
          ),
        const SizedBox(height: Space.s2),
        _accountChoice(),
        if (added.isNotEmpty) ...[
          const SizedBox(height: Space.s2),
          AddedNames(added, tint: _invoiceColor),
        ],
        for (final MapEntry(key: day, value: group) in days) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Space.s2,
              Space.s4,
              Space.s2,
              Space.s2,
            ),
            child: Text(
              formatMEd(day),
              style: const TextStyle(
                fontSize: TextSize.body,
                fontWeight: FontWeight.w700,
                color: AppColors.muted,
              ),
            ),
          ),
          QuoteBoard([
            for (final (i, e) in group)
              if (found.doubtful[e.id] case final doubt?)
                _doubtfulRow(e, i, doubt.reason, flips: doubt.other != null)
              else
                _row(e, i),
          ]),
        ],
      ],
    );
  }

  /// 讀到: how many entries, what they change the book by in each
  /// currency ([Import.totals]), and the lines skipped.
  Widget _summary(Import found, Map<String, int> totals) {
    final color = _color;
    return ColorCard(
      color: color,
      amount: 0.22,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '讀到',
                  style: TextStyle(
                    fontSize: TextSize.small,
                    fontWeight: FontWeight.w700,
                    color: deepOf(color),
                  ),
                ),
                Text(
                  countOf(found.entries.length, CountUnit.entries),
                  style: const TextStyle(
                    fontSize: TextSize.figure,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  '合計 ${[for (final MapEntry(:key, :value) in totals.entries) key == homeCode ? widget.ledger.moneySigned(value) : widget.ledger.orDots('${value < 0 ? '−' : '+'}'
                          '${amountIn(value.abs(), key)}')].join('、')}',
                  style: TextStyle(
                    fontSize: TextSize.body,
                    color: deepOf(color),
                  ),
                ),
              ],
            ),
          ),
          if (found.skipped > 0)
            TextButton(
              onPressed: () => _skipped(found),
              style: wordButton(
                deepOf(color),
                minimumSize: Size(0, Space.target),
              ),
              child: Text(
                '略過 ${found.skipped} 行 ⓘ',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
        ],
      ),
    );
  }

  /// The account entries without one are booked to, or invoices paid
  /// from.
  Widget _accountChoice() {
    return ColorCard(
      color: AppColors.accent,
      amount: 0.1,
      radius: Radii.large,
      onTap: _pickAccount,
      label: widget.invoices ? '付款帳戶' : '沒填帳戶時',
      padding: const EdgeInsets.symmetric(
        horizontal: Space.s4,
        vertical: Space.s4,
      ),
      child: Row(
        children: [
          const GlyphIcon(Glyph.wallet, size: 20, color: AppColors.accent),
          const SizedBox(width: Space.s2),
          Text(
            widget.invoices ? '付款帳戶' : '沒填帳戶時記到',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const Spacer(),
          Text(
            '${widget.ledger.account(_account).name} ›',
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: AppColors.accent,
            ),
          ),
        ],
      ),
    );
  }

  /// A line the person decides on (D147): it says why, and a tick books
  /// it as shown: income at first, spending once changed below it. One
  /// the book would refuse as spending ([flips] false) offers no change.
  Widget _doubtfulRow(Entry e, int i, String reason, {required bool flips}) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          _row(e, i, reason: reason),
          if (flips)
            SmallLink(
              importReadAsWords(spending: e.type == EntryType.income),
              () => _flipLine(e.id, i),
            ),
        ],
      );

  Widget _row(Entry e, int i, {String? reason}) {
    final ledger = widget.ledger;
    final ticked = !_left.contains(i);
    // Its category, and whether its worth at home is an estimate (D123).
    final detail = [
      ?reason,
      if (e.category.isNotEmpty) e.category,
      if (_found?.estimated[e.id] case final found?)
        importEstimatedWords(found, oldBoard: boardTooOldWords),
    ];
    return QuoteRow(
      onTap: () => _toggle(i),
      lead: TickSwitch(
        value: ticked,
        color: _color,
        label: e.title,
        onChanged: (_) => _toggle(i),
      ),
      title: [
        if (e.holding != null) e.holding!,
        if (e.to != null)
          '轉到 ${ledger.account(e.to!).name}'
        else if (e.merchant.isNotEmpty)
          e.merchant
        else
          e.title,
      ].join(' · '),
      detail: detail.isEmpty ? null : detail.join(' · '),
      trailing: RowFigure(
        entryAmount(e, currency: ledger.account(e.account).currency),
        spoken: entrySpoken(e, currency: ledger.account(e.account).currency),
        color: ticked ? entryTone(e) : AppColors.faint,
      ),
    );
  }

  Widget _bottom() {
    final count = _chosen?.entries.length ?? 0;
    return Container(
      color: AppColors.paper,
      padding: const EdgeInsets.fromLTRB(
        Space.s5,
        Space.s2,
        Space.s5,
        Space.s4,
      ),
      child: PanelButton(
        count == 0 ? '沒有勾選的紀錄' : '匯入 ${countOf(count, CountUnit.entries)}',
        color: count == 0 ? null : _color,
        onTap: count == 0 ? null : _add,
      ),
    );
  }
}

/// 貼上 or 選檔案: a big square in the import's colour.
class _BigChoice extends StatelessWidget {
  const _BigChoice({
    required this.glyph,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final Glyph glyph;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ColorCard(
    color: color,
    onTap: onTap,
    label: label,
    padding: const EdgeInsets.symmetric(vertical: Space.s6),
    child: Column(
      children: [
        SquareIcon(glyph, color, size: IconTile.hero),
        const SizedBox(height: Space.s3),
        Text(
          label,
          style: TextStyle(
            fontSize: TextSize.heading,
            fontWeight: FontWeight.w800,
            color: deepOf(color),
          ),
        ),
      ],
    ),
  );
}

/// What an import reads of [ledger]: its readers, services and rules,
/// and the entries lately deleted.
LedgerImports importBookOf(Ledger ledger) => LedgerImports(
  accountReader: ledger.accounts,
  categoryReader: ledger.categories,
  entryReader: ledger.entries,
  queries: ledger.entryQueryService,
  validator: ledger.entryValidator,
  marketData: ledger.marketData,
  recurring: ledger.recurring,
  trashed: [for (final t in ledger.trash.all) t.entry],
  today: ledger.today,
  newId: ledger.newId,
);
