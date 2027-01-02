import 'package:core/money/amount_format.dart' show trimmedDecimals;
import 'package:core/money/amount_parser.dart' show parseDecimal;
import 'package:core/money/price.dart' show timesPrice;
import 'package:design/design_system.dart';
import 'package:design/display/date.dart' show formatYMd;
import 'package:design/glyphs.dart';
import 'package:design/number_pad.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';
import 'package:flutter/material.dart';
import 'package:ledger_entries/model.dart';

import '../calc/past_drafts.dart';
import '../calc/stock_names.dart';
import '../model/words.dart';
import 'investments_looks.dart';
import 'stock_picker.dart';

/// Opens the sheet of a new past trade, or of [trade]; what it did is told
/// with 復原 once it closes.
Future<void> editPastTrade(
  BuildContext context,
  PastScope scope, {
  Entry? trade,
}) async {
  final done = await showSheet<_Done>(
    context,
    (_) => _PastTradeSheet(scope: scope, trade: trade),
  );
  if (done == null || !context.mounted) return;
  scope.tell(context, done.words, done.undo);
}

/// What the sheet did, and what takes it back.
typedef _Done = ({String words, VoidCallback undo});

/// A past trade: a buy, a sale or shares given (配股), its stock, shares
/// and price, on the app's own keys, and its day, which a buy may leave
/// out.
class _PastTradeSheet extends StatefulWidget {
  const _PastTradeSheet({required this.scope, this.trade});

  final PastScope scope;
  final Entry? trade;

  @override
  State<_PastTradeSheet> createState() => _PastTradeSheetState();
}

class _PastTradeSheetState extends State<_PastTradeSheet> {
  PastScope get _scope => widget.scope;
  Entry? get _was => widget.trade;

  /// How a price is typed: to the thousandth, as an average cost may be.
  static const _priceDecimals = 4;

  static String _priceOf(Entry e) => e.shares == 0
      ? ''
      : trimmedDecimals(e.sharePrice, _priceDecimals, grouped: false);

  late final _sharesWas = switch (_was?.shares) {
    final shares? => '$shares',
    null => '',
  };
  late final _priceWas = switch (_was) {
    final e? => _priceOf(e),
    null => '',
  };
  late final _shares = TextEditingController(text: _sharesWas);
  late final _price = TextEditingController(text: _priceWas);
  final _inShares = FocusNode();
  final _inPrice = FocusNode();

  late var _type = _was?.type ?? EntryType.buy;
  late var _code = _was?.holding;
  late DateTime? _day = _dayOf(_was);
  late final Future<StockNames> _names = _scope.names();
  var _known = StockNames.none;
  String? _problem;

  static DateTime? _dayOf(Entry? e) => e == null || e.isUndated ? null : e.date;

  static const _types = [EntryType.buy, EntryType.sell, EntryType.dividend];

  bool get _priced => _type != EntryType.dividend;

  @override
  void initState() {
    super.initState();
    _inShares.addListener(_moved);
    _inPrice.addListener(_moved);
    _take().ignore();
  }

  Future<void> _take() async {
    final names = await _names;
    if (mounted) setState(() => _known = names);
  }

  void _moved() => setState(() {});

  @override
  void dispose() {
    for (final held in <ChangeNotifier>[_shares, _price, _inShares, _inPrice]) {
      held.dispose();
    }
    super.dispose();
  }

  bool get _changed =>
      _type != (_was?.type ?? EntryType.buy) ||
      _code != _was?.holding ||
      _day != _dayOf(_was) ||
      _shares.text != _sharesWas ||
      _price.text != _priceWas;

  /// The trade as the sheet has it, or what it still lacks.
  (Entry?, String?) _written() {
    final code = _code;
    final shares = (parseDecimal(_shares.text) ?? 0).toInt();
    final price = parseDecimal(_price.text) ?? 0;
    if (code == null) return (null, PastWords.needsStock);
    if (shares <= 0) return (null, PastWords.needsShares);
    if (_priced && price <= 0) return (null, PastWords.needsPrice);
    if (_day == null && _type != EntryType.buy) {
      return (null, PastWords.needsDay);
    }
    final was = _was;
    // A statement's sum is kept to the dollar until a figure is changed;
    // put right, a price it was cut to the dollar from leaves it too.
    final same =
        was != null &&
        was.type == _type &&
        _shares.text == _sharesWas &&
        (_price.text == _priceWas ||
            was.amount == (shares * price + 1e-6).floor());
    // So is where an undated one was put.
    final stays =
        was != null && was.isUndated && was.holding == code && _day == null;
    return (
      pastTrade(
        id: was?.id ?? _scope.past.newId(),
        type: _type,
        code: code,
        shares: shares,
        day: _day,
        undated: () => stays ? was.date : _scope.past.undatedDayOf(code),
        amount: !_priced
            ? 0
            : same
            ? was.amount
            : timesPrice(shares, price),
        price: price,
        fee: was?.fee ?? 0,
        tax: _type == EntryType.sell ? was?.tax ?? 0 : 0,
        split: was != null && was.split && !_priced,
        dayTrade: was != null && was.dayTrade && _type == EntryType.sell,
      ),
      null,
    );
  }

  void _save() {
    final (trade, lacks) = _written();
    if (trade == null) {
      setState(() => _problem = lacks);
      return;
    }
    final undo = _scope.keep(context, [trade], replacing: [?_was?.id]);
    if (undo == null) return;
    EditGuard.close<_Done>(context, (
      words: _was == null ? PastWords.added : PastWords.changed,
      undo: undo,
    ));
  }

  void _remove() {
    final undo = _scope.keep(context, const [], replacing: [_was!.id]);
    if (undo == null) return;
    EditGuard.close<_Done>(context, (words: PastWords.removed, undo: undo));
  }

  Future<void> _pickStock() async {
    final code = await pickStock(
      context,
      names: _names,
      held: _scope.book.reads.holdings,
    );
    if (code == null || !mounted) return;
    setState(() {
      _code = code;
      _problem = null;
    });
    (_shares.text.isEmpty ? _inShares : _inPrice).requestFocus();
  }

  Future<void> _pickDay() async {
    final today = _scope.book.view.today;
    final day = await _scope.looks.pickDate(
      context,
      title: PastWords.pickDay,
      selected: _day ?? today,
      latest: today,
    );
    if (day == null || !mounted) return;
    setState(() {
      _day = day;
      _problem = null;
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_shares, _price]),
    builder: (context, form) => EditGuard(changed: _changed, child: form!),
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _title(),
          // The mark to delete stands taller than the words.
          SizedBox(height: _was == null ? Space.s3 : Space.half),
          Segments(
            labels: const [
              InvestWords.buy,
              InvestWords.sell,
              InvestWords.stockDividend,
            ],
            selected: _types.indexOf(_type),
            onChanged: (i) => setState(() => _type = _types[i]),
          ),
          const SizedBox(height: Space.s2),
          _stockRow(),
          const SizedBox(height: Space.s2),
          _figures(),
          const SizedBox(height: Space.s2),
          _dayRow(),
          if (_was case final was? when was.fee + was.tax > 0)
            Padding(
              padding: const EdgeInsets.only(top: Space.s2, left: Space.s1),
              child: Text(
                PastWords.charges(
                  _scope.book.money(was.fee),
                  _scope.book.money(was.tax),
                ),
                style: mutedSmall,
              ),
            ),
          if (_problem case final problem?)
            Padding(
              padding: const EdgeInsets.only(top: Space.s2, left: Space.s1),
              child: Text(problem, style: dangerText),
            ),
          const SizedBox(height: Space.s3),
          _keys(),
          const SizedBox(height: Space.s3),
          Row(
            children: [
              const Expanded(child: CancelButton()),
              const SizedBox(width: Space.s2),
              Expanded(
                flex: 2,
                child: PanelButton(
                  Words.done,
                  color: AppColors.accent,
                  onTap: _save,
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  /// The shares, and for a buy or a sell the price of one beside them.
  Widget _figures() => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: _box(
          _type == EntryType.buy && _day == null
              ? PastWords.sharesNow
              : PastWords.shares,
          _shares,
          _inShares,
          _wholeOnly,
        ),
      ),
      if (_priced) ...[
        const SizedBox(width: Space.s2),
        Expanded(child: _box(PastWords.price, _price, _inPrice, _decimals)),
      ],
    ],
  );

  Widget _title() {
    final title = Semantics(
      header: true,
      child: Text(
        _was == null ? PastWords.addTitle : PastWords.editTitle,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: TextSize.heading,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
    if (_was == null) return title;
    return Row(
      children: [
        const SizedBox(width: Space.target),
        Expanded(child: title),
        IconButton(
          tooltip: Words.delete,
          onPressed: _remove,
          icon: const GlyphIcon(Glyph.trash, size: 20, color: AppColors.muted),
        ),
      ],
    );
  }

  static const _value = TextStyle(
    fontSize: TextSize.title,
    fontWeight: FontWeight.w700,
  );

  /// A label and what was chosen for it, which a tap chooses.
  Widget _choice(
    String label,
    String? chosen, {
    required String empty,
    required VoidCallback onTap,
  }) => MergeSemantics(
    child: Semantics(
      button: true,
      child: GroupBox(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.s4,
          vertical: Space.s2,
        ),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: Space.target - 2 * Space.s2,
          ),
          child: Row(
            children: [
              Text(label, style: mutedSmall),
              const SizedBox(width: Space.s3),
              Expanded(
                child: OneLine(
                  chosen ?? empty,
                  alignment: Alignment.centerRight,
                  style: chosen == null ? mutedBody : _value,
                ),
              ),
              const SizedBox(width: Space.s1),
              const GlyphIcon(Glyph.next, size: 16, color: AppColors.muted),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _stockRow() {
    final code = _code;
    final name = _known.names[code];
    return _choice(
      PastWords.stock,
      code == null
          ? null
          : name == null
          ? code
          : '$name  $code',
      empty: PastWords.pickStock,
      onTap: () => _pickStock().ignore(),
    );
  }

  /// The day, and beside it that it is not remembered, for a buy.
  Widget _dayRow() => Row(
    children: [
      Expanded(
        child: _choice(
          PastWords.day,
          _day == null ? null : formatYMd(_day!),
          empty: PastWords.pickDay,
          onTap: () => _pickDay().ignore(),
        ),
      ),
      if (_type == EntryType.buy) ...[
        const SizedBox(width: Space.s2),
        ChoicePill(
          label: PastWords.forgotten,
          background: PressColors.choice,
          selected: _day == null,
          onTap: () => setState(() => _day = null),
        ),
      ],
    ],
  );

  static final _wholeOnly = PlainNumberFormatter();
  static final _decimals = PlainNumberFormatter(
    whole: 6,
    decimals: _priceDecimals,
  );

  /// A number typed on the app's own keys, its ground stronger while the
  /// keys type into it.
  Widget _box(
    String label,
    TextEditingController typed,
    FocusNode focus,
    PlainNumberFormatter formatter,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.only(left: Space.s1, bottom: Space.half),
        child: Text(label, style: mutedSmall),
      ),
      Semantics(
        label: label,
        child: TextField(
          controller: typed,
          focusNode: focus,
          autofocus: focus == _inShares && _code != null && _was == null,
          keyboardType: PadTyping.keyboard,
          inputFormatters: [formatter],
          cursorColor: AppColors.accent,
          style: const TextStyle(
            fontSize: TextSize.large,
            fontWeight: FontWeight.w700,
          ),
          decoration: InputDecoration(
            filled: true,
            fillColor: focus.hasFocus ? AppColors.hero : AppColors.group,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: Space.s4,
              vertical: Space.s3,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(Radii.large),
              borderSide: BorderSide.none,
            ),
          ),
        ),
      ),
    ],
  );

  /// The keys, typing where the caret is: the shares until the price is
  /// touched.
  Widget _keys() {
    final price = _priced && _inPrice.hasFocus;
    return NumberKeys(
      field: price ? _price : _shares,
      formatters: [price ? _decimals : _wholeOnly],
      decimal: price,
      onTyped: () {
        if (!price && !_inShares.hasFocus) _inShares.requestFocus();
        if (_problem != null) setState(() => _problem = null);
      },
    );
  }
}
