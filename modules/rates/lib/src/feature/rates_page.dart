import 'dart:async';

import 'package:core/foundation_values.dart' show Currency;
import 'package:design/design_system.dart';
import 'package:design/display/amount.dart' show currencyName;
import 'package:design/glyphs.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../calc/exchange.dart';
import '../calc/rate_days.dart';
import '../model/words.dart';
import 'exchange_ends.dart';
import 'place_card.dart';
import 'place_picker.dart';
import 'rate_foot.dart';
import 'rates_scope.dart';

/// 匯率: a sum of NT$ in the currency chosen, or the other way round, over
/// a card for each place shown with its rate, the one its 走勢 shows too.
/// The rates are looked for as the page opens and as the app comes back to
/// it; those kept from the last time stand until then, and when there are
/// none new.
class RatesPage extends StatefulWidget {
  const RatesPage({super.key, required this.scope});

  final RatesScope scope;

  @override
  State<RatesPage> createState() => _RatesPageState();
}

class _RatesPageState extends State<RatesPage> {
  RatesScope get scope => widget.scope;

  /// The sum the page works out: kept as it changes, for the next time.
  late var _asked = scope.first;

  late final AppLifecycleListener _back;

  @override
  void dispose() {
    _back.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _back = lookAgainOnReturn(scope.book);
    // After this frame: both are told to this page too.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final shown = scope.book.shown;
      if (!shown.contains(_asked.code)) {
        scope.book.show([...shown, _asked.code]);
      }
      if (_asked != scope.book.asked) scope.book.ask(_asked);
      unawaited(scope.book.fetch());
    });
  }

  void _ask(Exchange next) {
    setState(() => _asked = next);
    scope.book.ask(next);
  }

  Future<void> _type() async {
    final typed = await scope.type(
      context,
      code: _asked.back ? _asked.code : Currency.ntd,
    );
    if (typed != null && typed > 0 && mounted) _ask(_asked.of(typed));
  }

  /// The line over time of the one chosen: from the row under the ends, or
  /// its card tapped again.
  void _openTrend() => scope.nav.open(RatesPages.trend, id: _asked.code);

  Future<void> _pick() => pickPlaces(
    context,
    shown: scope.book.shown,
    onChanged: (codes) {
      scope.book.show(codes);
      // The one the ends show is always among the cards.
      if (!codes.contains(_asked.code)) _ask(_asked.into(codes.first));
    },
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: scope.changes,
    builder: (context, _) {
      final days = scope.book.days;
      return HeadedList(
        padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s8),
        header: CenterHeader(RateWords.title, onBack: scope.nav.back),
        children: days.isEmpty ? [_none()] : _rates(days),
      );
    },
  );

  /// The places' cards over [width], three to a row, two with large text.
  Widget _places(RateDays days, double width) {
    final columns = largeText(context) ? 2 : 3;
    final cards = [
      for (final code in scope.book.shown)
        (code, days.worthOf(code), days.moveOf(code)),
    ];
    final under = PlaceCard.movesUnder(
      context,
      (width - Space.s2 * (columns - 1)) / columns,
      [for (final (_, worth, move) in cards) (worth, move)],
    );
    return CardGrid(columns: columns, gap: Space.s2, [
      for (final (code, worth, move) in cards)
        PlaceCard(
          code: code,
          worth: worth,
          move: move,
          chosen: code == _asked.code,
          onTap: code == _asked.code
              ? _openTrend
              : () => _ask(_asked.into(code)),
          under: under,
        ),
      AddPlaceCard(onTap: _pick, under: under),
    ]);
  }

  /// Before the first rates come, or when they do not.
  Widget _none() => Padding(
    padding: const EdgeInsets.only(top: Space.s20),
    child: scope.book.fetching
        ? const LoadingState(label: RateWords.looking)
        : EmptyState(
            glyph: Glyph.worldDollar,
            color: ToolColors.rates,
            message: scope.book.problem ?? RateWords.nothing,
            action: scope.book.canFetch ? RateWords.again : null,
            onAction: scope.book.canFetch ? _again : null,
          ),
  );

  void _again() => unawaited(scope.book.fetch(force: true));

  List<Widget> _rates(RateDays days) {
    final worth = days.worthOf(_asked.code);
    return [
      ExchangeEnds(
        asked: _asked,
        worth: worth,
        onSum: _type,
        onSwap: () => _ask(_asked.turned()),
      ),
      _Line(code: _asked.code, worth: worth, onTap: _openTrend),
      LayoutBuilder(builder: (context, box) => _places(days, box.maxWidth)),
      const SizedBox(height: Space.s3),
      RateFoot(days: days, code: _asked.code),
      if (scope.book.problem case final problem?) _Stale(problem, _again),
    ];
  }
}

/// What one unit of the currency chosen is worth, which opens its line
/// over time.
class _Line extends StatelessWidget {
  const _Line({required this.code, required this.worth, required this.onTap});

  final String code;
  final double? worth;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final worth = this.worth;
    final name = currencyName(code);
    const strong = TextStyle(
      fontSize: TextSize.small,
      fontWeight: FontWeight.w700,
      color: AppColors.accent,
    );
    return MergeSemantics(
      child: TapArea(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Space.target),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.s1),
            child: Row(
              children: [
                Expanded(
                  child: OneLine(
                    worth == null ? name : RateWords.worth(name, worth),
                    style: mutedSmall.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(width: Space.s2),
                const Text(RateLineWords.title, style: strong),
                const GlyphIcon(Glyph.next, size: 14, color: AppColors.accent),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Why there are no newer rates than those shown, and another try.
class _Stale extends StatelessWidget {
  const _Stale(this.problem, this.onAgain);

  final String problem;
  final VoidCallback onAgain;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Text(problem, style: mutedCaption),
      TextButton(onPressed: onAgain, child: const Text(RateWords.again)),
    ],
  );
}
