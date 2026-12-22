import 'package:domain/investments.dart' show Holding;

/// A part of what is held, as 投資's ring draws it: one stock, by its
/// code, or the smaller ones together (no code), count of them.
typedef HoldingShare = ({String? code, int value, int count});

/// How many parts the ring has at most: with more stocks than that, the
/// largest four and the others as one.
const mostShares = 5;

/// [held] as the parts of a whole, the largest first and the others last;
/// a stock worth nothing now is no part of it.
List<HoldingShare> holdingShares(Iterable<Holding> held) {
  final bySize = [
    for (final h in held)
      if (h.value > 0) h,
  ]..sort((a, b) => b.value.compareTo(a.value));
  final apart = bySize.length > mostShares ? mostShares - 1 : bySize.length;
  final rest = bySize.skip(apart);
  return [
    for (final h in bySize.take(apart))
      (code: h.code, value: h.value, count: 1),
    if (rest.isNotEmpty)
      (
        code: null,
        value: rest.fold(0, (sum, h) => sum + h.value),
        count: rest.length,
      ),
  ];
}
