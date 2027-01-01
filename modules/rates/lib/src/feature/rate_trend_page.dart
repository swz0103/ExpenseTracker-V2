import 'dart:async';

import 'package:design/design_system.dart';
import 'package:design/display/amount.dart' show currencyName;
import 'package:design/glyphs.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../calc/rate_days.dart';
import '../calc/rate_line.dart';
import '../model/words.dart';
import 'rate_foot.dart';
import 'rate_trend_chart.dart';
import 'rate_trend_head.dart';
import 'rates_scope.dart';

/// 走勢 of one currency: its postcard with the rate its card on 匯率 has,
/// over the line of the last year, which is read as the page opens and
/// ends on that very rate.
class RateTrendPage extends StatefulWidget {
  const RateTrendPage({super.key, required this.scope});

  final RatesScope scope;

  @override
  State<RateTrendPage> createState() => _RateTrendPageState();
}

class _RateTrendPageState extends State<RateTrendPage> {
  RatesScope get scope => widget.scope;

  late final _code = scope.page.id ?? scope.book.asked.code;

  RateLine? _year;
  var _reading = true;

  /// [_year] ending on the rate over it, laid again only when either is
  /// another: the line drawn keeps the finger's day until then. One too
  /// short to draw stays so.
  RateLine? _line;
  (RateLine, RateDays)? _lineOf;

  RateLine? _lineOver(RateDays days) {
    final year = _year;
    if (year == null || year.days.length < 2) return null;
    if (_line case final line? when _lineOf == (year, days)) return line;
    _lineOf = (year, days);
    return _line = year.endingAs(days, _code);
  }

  late final AppLifecycleListener _back;

  @override
  void initState() {
    super.initState();
    _back = lookAgainOnReturn(scope.book);
    unawaited(_read());
    // After this frame: this page is told of it too.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(scope.book.fetch());
    });
  }

  @override
  void dispose() {
    _back.dispose();
    super.dispose();
  }

  Future<void> _read() async {
    final year = await scope.book.yearOf(_code);
    if (!mounted) return;
    setState(() {
      _reading = false;
      _year = year;
    });
  }

  void _again() {
    setState(() => _reading = true);
    unawaited(_read());
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: scope.changes,
    builder: (context, _) {
      final name = currencyName(_code);
      final days = scope.book.days;
      final year = _lineOver(days);
      return HeadedList(
        padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s8),
        header: CenterHeader(name, onBack: scope.nav.back),
        children: [
          RateTrendHead(
            code: _code,
            name: name,
            worth: days.worthOf(_code),
            move: days.moveOf(_code),
          ),
          const SizedBox(height: Space.s4),
          if (year != null) ...[
            RateTrendChart(year: year),
            const SizedBox(height: Space.s3),
            RateFoot(days: days, code: _code),
            if (year.old)
              Sentence(
                RateLineWords.old(_year!.days.last.$1),
                style: mutedCaption,
              ),
          ] else
            SizedBox(
              height: RateTrendChart.heightOf(context),
              child: _reading
                  ? const LoadingState(label: RateLineWords.looking)
                  : Center(
                      child: EmptyState(
                        glyph: Glyph.chartLine,
                        color: ToolColors.rates,
                        message: RateLineWords.nothing,
                        action: scope.book.canFetch ? RateWords.again : null,
                        onAction: scope.book.canFetch ? _again : null,
                      ),
                    ),
            ),
        ],
      );
    },
  );
}
