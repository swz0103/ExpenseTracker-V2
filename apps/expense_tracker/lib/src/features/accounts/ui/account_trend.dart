import 'package:flutter/material.dart';

import 'package:core/time/utc_days.dart' show monthsAfter;
import 'package:design/charts/trend_line.dart';
import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/display/shown.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';

import '../../../core/ledger/ledger.dart';
import '../../../core/messages/account_messages.dart';
import '../../../core/widgets/icons.dart';

/// How far back an account's line goes, each with its word on the
/// segments and what the change beside the balance is over.
enum TrendRange {
  month1(1, AccountWords.month1, AccountWords.lastMonth),
  month3(3, AccountWords.month3, AccountWords.last3),
  month6(6, AccountWords.month6, AccountWords.last6),
  year(12, AccountWords.year, AccountWords.lastYear),
  all(null, AccountWords.all, AccountWords.sinceStart);

  const TrendRange(this.months, this.label, this.over);

  /// Null for the whole of the account.
  final int? months;
  final String label;
  final String over;
}

/// The top of an account's page: its kind and balance in the middle, how
/// much it changed over the range shown, and the balance as a line over
/// that range. The segments pick the range; two fingers spread or pinched
/// on the line show fewer or more days than they do.
class AccountTrend extends StatefulWidget {
  const AccountTrend({
    super.key,
    required this.balances,
    required this.today,
    required this.hidden,
    required this.account,
  });

  final BalanceService balances;
  final DateTime today;

  /// Whether amounts are hidden: the line stays, its figures are dots.
  final bool hidden;
  final Account account;

  @override
  State<AccountTrend> createState() => _AccountTrendState();
}

class _AccountTrendState extends State<AccountTrend> {
  var _range = TrendRange.month1;

  /// The days shown since two fingers set them; null while a segment does.
  int? _days;

  /// The days shown when the fingers went down.
  var _daysAtTouch = 0;

  /// The fewest days two fingers go down to.
  static const _leastDays = 7;

  BalanceService get _balances => widget.balances;
  Shown get _shown => Shown(widget.hidden);
  Account get _account => widget.account;
  DateTime get _today => widget.today;

  /// The day before the account's first change, so the line of 全部
  /// starts on the opening balance; a month back when it has none, or
  /// none that old.
  DateTime get _start {
    final month = monthsAfter(_today, -1);
    final first = _balances.firstChange(_account.id);
    if (first == null) return month;
    final before = first.subtract(const Duration(days: 1));
    return before.isBefore(month) ? before : month;
  }

  DateTime get _from => switch ((_days, _range.months)) {
    (final days?, _) => _today.subtract(Duration(days: days)),
    (null, final months?) => monthsAfter(_today, -months),
    (null, null) => _start,
  };

  String get _over => switch (_days) {
    final days? => AccountWords.lastDays(countOf(days, CountUnit.days)),
    null => _range.over,
  };

  void _zoom(ScaleUpdateDetails touch) {
    // One finger moves the page or nothing.
    if (touch.pointerCount < 2 || touch.scale <= 0) return;
    final most = _today.difference(_start).inDays;
    final days = (_daysAtTouch / touch.scale).round().clamp(_leastDays, most);
    if (days != _days) setState(() => _days = days);
  }

  @override
  Widget build(BuildContext context) {
    final code = _account.currency;
    final color = accountColor(_account);
    final balance = _balances.balance(_account.id);
    final points = _balances.trend(_account.id, from: _from);
    final change = points.last.value - points.first.value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: Space.s2),
        Text(
          groupName(_account.kind),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: TextSize.small,
            fontWeight: FontWeight.w700,
            color: deepOf(color),
          ),
        ),
        OneLine(
          _shown.moneyIn(balance, code),
          alignment: Alignment.center,
          textAlign: TextAlign.center,
          semanticsLabel: _shown.spoken(
            balance,
            currency: code,
            sense: AmountSense.plain,
          ),
          style: TextStyle(
            fontSize: TextSize.big,
            fontWeight: FontWeight.w800,
            height: 1.15,
            color: AppColors.ofBalance(balance),
          ),
        ),
        const SizedBox(height: Space.s2),
        Center(child: _changed(change)),
        const SizedBox(height: Space.s3),
        GestureDetector(
          // The segments under it do the same for a screen reader.
          excludeFromSemantics: true,
          onScaleStart: (_) => _daysAtTouch = _today.difference(_from).inDays,
          onScaleUpdate: _zoom,
          child: TrendLine(
            points: points,
            color: color,
            spoken: _spoken(points),
            hidden: widget.hidden,
            height: 150,
          ),
        ),
        const SizedBox(height: Space.s2),
        Segments(
          labels: [for (final r in TrendRange.values) r.label],
          // None while two fingers set the days.
          selected: _days == null ? _range.index : -1,
          onChanged: (i) => setState(() {
            _range = TrendRange.values[i];
            _days = null;
          }),
        ),
      ],
    );
  }

  /// 近 1 個月 +31,481.
  Widget _changed(int change) {
    final code = _account.currency;
    final shown = shownAmount(
      change,
      currency: code,
      sense: AmountSense.signed,
      hidden: widget.hidden,
    );
    return Semantics(
      label: '$_over ${_shown.spoken(change, currency: code)}',
      excludeSemantics: true,
      child: Pill(
        '$_over $shown',
        tinted: true,
        color: change > 0
            ? AppColors.positive
            : change < 0
            ? AppColors.negative
            : AppColors.muted,
      ),
    );
  }

  String _spoken(List<TrendPoint> points) {
    final values = [for (final p in points) p.value]..sort();
    String said(int value) => _shown.spoken(
      value,
      currency: _account.currency,
      sense: AmountSense.plain,
    );
    return AccountWords.line(
      range: _over,
      from: said(points.first.value),
      to: said(points.last.value),
      high: said(values.last),
      low: said(values.first),
    );
  }
}
