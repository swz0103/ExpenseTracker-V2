import 'package:flutter_test/flutter_test.dart';

import 'held.dart';

/// How a timing gate is judged (audit TST-01, R136-3): [measure] takes
/// the gate's samples and gives its verdict; over its limit, the samples
/// are taken once more and the gate fails only when over it twice in a
/// row, so a shared runner's one slow moment does not fail a pull request
/// while a real slowdown still does.
///
/// Only the measurement is taken again. The test is never run again (no
/// `retry` in dart_test.yaml): what the gate checks is right, a book's
/// size, the parity, the problems found, fails at once wherever it is
/// written, a failed `expect` inside [measure] included, and an
/// inconclusive verdict is not measured again ([expectShare] decides).
/// [said] takes what is said of the first measurement (printed by
/// default); the verdict's figures are printed by [expectShare].
Future<void> timingGate(
  String name,
  Future<Judged> Function() measure, {
  Map<String, String>? environment,
  void Function(String line)? said,
}) async {
  final say = said ?? _print;
  var result = await measure();
  if (result.verdict == ShareVerdict.fail) {
    say(result.describe(name));
    say('$name: OVER ITS LIMIT ONCE, measured again (TST-01)');
    result = await measure();
  }
  expectShare(result, name, environment: environment);
}

void _print(String line) {
  // ignore: avoid_print
  print(line);
}

/// A gate judged on figures of one measurement against their limits, each
/// [Bound] in [figures] by its name: passes only when every figure keeps
/// to its bound. Taken from a quiet host or not, it counts (`leastOf`
/// keeps the least of its runs).
final class Bounded implements Judged {
  Bounded(this.figures);

  final Map<String, Bound> figures;

  @override
  ShareVerdict get verdict => figures.values.every((b) => b.kept)
      ? ShareVerdict.pass
      : ShareVerdict.fail;

  @override
  int get cleanCount => 1;

  @override
  int get taken => 1;

  @override
  String describe(String name) =>
      '$name: ${verdict.name.toUpperCase()}; '
      '${[for (final MapEntry(:key, :value) in figures.entries) '$key $value'].join(', ')}';
}

/// A figure measured and the limit it keeps to: under it
/// ([Bound.under]), or at most it ([Bound.atMost]).
final class Bound {
  const Bound.under(this.value, this.limit) : inclusive = false;
  const Bound.atMost(this.value, this.limit) : inclusive = true;

  final num value;
  final num limit;
  final bool inclusive;

  bool get kept => inclusive ? value <= limit : value < limit;

  @override
  String toString() =>
      '${_figure(value)} ${inclusive ? 'at most' : 'under'} ${_figure(limit)}'
      '${kept ? '' : ' OVER'}';

  static String _figure(num n) => n is int ? '$n' : n.toStringAsFixed(3);
}
