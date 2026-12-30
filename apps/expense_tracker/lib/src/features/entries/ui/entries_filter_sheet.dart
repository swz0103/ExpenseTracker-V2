import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:design/sizes.dart';
import 'package:core/money/amount_parser.dart';
import 'package:flutter/material.dart';

import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';

import '../../../core/messages/flow_messages.dart';
import '../../../core/ledger/ledger.dart';
import '../../../core/messages/amount_messages.dart';
import '../../../core/widgets/pickers.dart';
import '../model/listed_days.dart';
import 'entries_filter_amount.dart';
import 'entry_filter.dart';

import 'package:design/display/date.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/words/words.dart';

import 'package:core/time/utc_days.dart';

/// Opens 篩選 over [current]; the filter applied, or null without 套用.
Future<EntryFilter?> showLedgerFilter(
  BuildContext context,
  Ledger ledger,
  EntryFilter current,
) => showPanel<EntryFilter>(
  context,
  (_) => _FilterSheet(ledger: ledger, initial: current),
);

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.ledger, required this.initial});

  final Ledger ledger;
  final EntryFilter initial;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

/// The quick spans of 日期, counted back from today.
enum _Span {
  month('依月份', null),
  week('近 7 天', 7),
  thirty('近 30 天', 30),
  custom(Words.custom, null);

  const _Span(this.label, this.days);

  final String label;
  final int? days;
}

class _FilterSheetState extends State<_FilterSheet> {
  late var _kind = widget.initial.kind;
  late var _account = widget.initial.account;
  late var _category = widget.initial.category;
  late var _range = widget.initial.range;
  late final _least = TextEditingController(
    text: widget.initial.least?.toString() ?? '',
  )..addListener(() => setState(() {}));
  late final _most = TextEditingController(
    text: widget.initial.most?.toString() ?? '',
  )..addListener(() => setState(() {}));

  /// A bound as typed, in whole NT\$, and why it is not one ([_problem]).
  static AmountResult _bound(TextEditingController c) =>
      parseAmount(c.text, scale: 0);
  static String? _problem(TextEditingController c) => typedProblem(_bound(c));

  /// Why 最多 is not taken: what is typed, or a bound below 最少, which
  /// would leave nothing listed.
  String? get _mostProblem {
    final typed = _problem(_most);
    if (typed != null) return typed;
    final least = _bound(_least).minorOrNull;
    final most = _bound(_most).minorOrNull;
    return least != null && most != null && least > most
        ? boundsReversedWords
        : null;
  }

  /// Today as a UTC midnight, so the quick spans step by calendar days
  /// whatever the phone's daylight saving does.
  DateTime get _today => dayOf(widget.ledger.today);

  @override
  void dispose() {
    _least.dispose();
    _most.dispose();
    super.dispose();
  }

  /// The quick span [_range] is, or 自訂 for any other days.
  _Span get _span {
    final range = _range;
    if (range == null) return _Span.month;
    final today = _today;
    for (final span in [_Span.week, _Span.thirty]) {
      final start = today.subtract(Duration(days: span.days! - 1));
      if (BusinessDate.of(range.end) == BusinessDate.of(today) &&
          BusinessDate.of(range.start) == BusinessDate.of(start)) {
        return span;
      }
    }
    return _Span.custom;
  }

  void _pickSpan(int index) {
    final span = _Span.values[index];
    final days = span.days;
    if (span == _Span.custom) {
      _pickRange();
    } else {
      final today = _today;
      setState(
        () => _range = days == null
            ? null
            : DateTimeRange(
                start: today.subtract(Duration(days: days - 1)),
                end: today,
              ),
      );
    }
  }

  Future<void> _pickRange() async {
    final picked = await pickDateRange(
      context,
      first: DateTime.utc(2000),
      last: lastListedDay(widget.ledger.entries, widget.ledger.today),
      initial: _range,
      title: '日期區間',
    );
    if (picked != null && mounted) setState(() => _range = picked);
  }

  Future<void> _pickAccount() async {
    final picked = await pickOption<String>(
      context,
      title: Words.account,
      selected: _account,
      columns: 3,
      options: accountOptions(widget.ledger),
    );
    if (picked != null && mounted) setState(() => _account = picked);
  }

  Future<void> _pickCategory() async {
    final ledger = widget.ledger;
    bool top(Category c) => c.parent == null;
    final picked = await pickOption<String>(
      context,
      title: Words.category,
      selected: _category,
      options: [
        ...categoryOptions(ledger, income: false, where: top),
        ...categoryOptions(ledger, income: true, where: top),
      ],
    );
    if (picked != null && mounted) setState(() => _category = picked);
  }

  void _clear() {
    setState(() {
      _kind = KindFilter.all;
      _account = null;
      _category = null;
      _range = null;
      _least.clear();
      _most.clear();
    });
  }

  void _apply() {
    if (_problem(_least) != null || _mostProblem != null) return;
    Navigator.of(context).pop(
      EntryFilter(
        kind: _kind,
        account: _account,
        category: _category,
        range: _range,
        least: _bound(_least).minorOrNull,
        most: _bound(_most).minorOrNull,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final range = _range;
    final span = _span;
    return CenterPanel(
      glyph: Glyph.sliders,
      color: AppColors.accent,
      title: '篩選',
      trailing: TextButton(
        onPressed: _clear,
        style: wordButton(AppColors.muted),
        child: const Text(FlowWords.clearFilters),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _kinds(),
          const _Heading(Words.date),
          Segments(
            labels: [
              for (final s in _Span.values)
                s == _Span.custom && span == _Span.custom && range != null
                    ? formatDayRange(range.start, range.end, today: _today)
                    : s.label,
            ],
            selected: span.index,
            onChanged: _pickSpan,
          ),
          const _Heading(Words.amount),
          Row(
            children: [
              Expanded(
                child: FilterAmountField(_least, '最少', error: _problem(_least)),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: Space.s2),
                child: ExcludeSemantics(child: Text('–', style: mutedText)),
              ),
              Expanded(
                child: FilterAmountField(_most, '最多', error: _mostProblem),
              ),
            ],
          ),
          const SizedBox(height: Space.s4),
          ..._choices(),
        ],
      ),
      actions: [
        PanelButton(Words.cancel, onTap: () => Navigator.of(context).pop()),
        PanelButton('套用', color: AppColors.accent, onTap: _apply),
      ],
    );
  }

  /// 全部, 支出, 收入 and the other kinds side by side, the chosen one
  /// marked; three to a row where six leave each less than 48 dp, or with
  /// large text, so each name is whole.
  Widget _kinds() {
    final tiles = [
      for (final kind in KindFilter.values)
        _KindTile(
          kind: kind,
          selected: kind == _kind,
          onTap: () => setState(() => _kind = kind),
        ),
    ];
    final large = largeText(context);
    return LayoutBuilder(
      builder: (context, box) {
        const gap = Space.s1;
        final each = (box.maxWidth + gap) / tiles.length - gap;
        return CardGrid(
          columns: large || each < Space.target ? 3 : tiles.length,
          gap: gap,
          tiles,
        );
      },
    );
  }

  /// The account and the category chosen, each opening its choices and
  /// cleared back to 全部.
  List<Widget> _choices() {
    final ledger = widget.ledger;
    final account = _account;
    final category = _category;
    return [
      _ChoiceRow(
        glyph: Glyph.wallet,
        color: Palette.teal,
        label: Words.account,
        value: account == null ? Words.all : ledger.account(account).name,
        onTap: _pickAccount,
        onClear: account == null ? null : () => setState(() => _account = null),
      ),
      const SizedBox(height: Space.s2),
      _ChoiceRow(
        glyph: Glyph.categories,
        color: Palette.orange,
        label: Words.category,
        value: category ?? Words.all,
        onTap: _pickCategory,
        onClear: category == null
            ? null
            : () => setState(() => _category = null),
      ),
    ];
  }
}

/// A heading over a part of the sheet.
class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Space.s4, bottom: Space.s2),
    child: Text(text, style: mutedText),
  );
}

/// One kind of entry as a square: its mark over its name, filled in the
/// kind's colour when chosen.
class _KindTile extends StatelessWidget {
  const _KindTile({
    required this.kind,
    required this.selected,
    required this.onTap,
  });

  final KindFilter kind;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (glyph, color) = switch (kind) {
      KindFilter.all => (Glyph.records, AppColors.accent),
      KindFilter.expense => (Glyph.payout, AppColors.negative),
      KindFilter.income => (Glyph.income, AppColors.positive),
      KindFilter.card => (Glyph.chipCard, AppColors.card),
      KindFilter.transfer => (Glyph.transfer, AppColors.transfer),
      KindFilter.investment => (Glyph.investment, AppColors.investment),
    };
    final ink = selected ? solidInk(color) : deepOf(color);
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: kind.label,
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: selected ? solidFill(color) : tintOf(color),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.large),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.s2),
            child: Column(
              children: [
                GlyphIcon(glyph, size: 20, color: ink),
                const SizedBox(height: Space.s1),
                Text(
                  kind.label,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: TextSize.caption,
                    fontWeight: FontWeight.w800,
                    color: ink,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 帳戶 or 分類: what is chosen, opening the choices; × goes back to all.
class _ChoiceRow extends StatelessWidget {
  const _ChoiceRow({
    required this.glyph,
    required this.color,
    required this.label,
    required this.value,
    required this.onTap,
    required this.onClear,
  });

  final Glyph glyph;
  final Color color;
  final String label;
  final String value;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final clear = onClear;
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(Radii.large),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: Controls.row),
          padding: const EdgeInsets.only(left: Space.s2, right: Space.s1),
          child: Row(
            children: [
              SquareIcon(glyph, color, size: IconTile.small),
              const SizedBox(width: Space.s2),
              Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(width: Space.s3),
              Expanded(
                child: WholeText(
                  value,
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: clear == null ? AppColors.ink : AppColors.accent,
                  ),
                ),
              ),
              if (clear != null)
                IconButton(
                  tooltip: '改回全部$label',
                  onPressed: clear,
                  icon: const GlyphIcon(
                    Glyph.close,
                    size: 16,
                    color: AppColors.muted,
                  ),
                )
              else
                const Padding(
                  padding: EdgeInsets.all(Space.s3),
                  child: GlyphIcon(
                    Glyph.next,
                    size: 16,
                    color: AppColors.muted,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
