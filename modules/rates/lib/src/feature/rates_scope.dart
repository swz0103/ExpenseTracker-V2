import 'package:flutter/widgets.dart';
import 'package:shell/book.dart';

import '../calc/exchange.dart';
import '../model/places.dart';
import '../model/rates_book.dart';

/// The rates module's pages.
abstract final class RatesPages {
  /// 匯率; on a currency's code, opened to turn that one into NT$.
  static const rates = PageKey('rates.rates');

  /// The line over time of the currency whose code it is on.
  static const trend = PageKey('rates.trend');
}

/// Asks for a new sum of [code] on the app's calculator: the one typed, in
/// hundredths; null when closed without one.
typedef TypeSum = Future<int?> Function(
  BuildContext context, {
  required String code,
});

/// 匯率 as it is given: the frame ([page]), the rates and what is kept of
/// the page ([book]), what tells when those change ([changes]), and the
/// app's calculator ([type]).
final class RatesScope {
  const RatesScope(this.page, this.book, this.changes, this.type);

  final PageContext page;
  final RatesBook book;
  final Listenable changes;
  final TypeSum type;

  ShellNav get nav => page.nav;

  /// What 匯率 opens on: the sum last worked out; or, opened on a
  /// currency, as from an account kept in it, as much of that one into
  /// NT$.
  Exchange get first => switch (page.id) {
    final code? when RatePlaces.all.contains(code) =>
      book.asked.into(code).turned(back: true),
    _ => book.asked,
  };
}
