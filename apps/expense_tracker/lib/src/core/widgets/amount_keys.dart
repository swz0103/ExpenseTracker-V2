import 'package:core/money/amount_parser.dart';
import 'package:core/money/amount_sum.dart';

export 'package:core/money/amount_parser.dart' show AmountResult;

/// Works out `12+3×4−5÷2` with × and ÷ before + and −. Returns null for
/// an expression that cannot be read, such as a trailing operator, or
/// one that divides by zero. Worked out exactly; the double is only the
/// nearest to the exact value.
double? evaluate(String expression) => evaluateSum(expression)?.toDouble();

/// What the amount keys have typed so far: digits and the four
/// operations, worked out as they are typed. Shared by the calculator
/// sheet and the keys in 記一筆.
final class AmountKeys {
  AmountKeys(this.expression, {this.decimal = false, int? scale})
    : scale = scale ?? (decimal ? 2 : 0);

  /// What was typed, such as `120+35`.
  String expression;

  /// Whether the amount takes two decimals, such as a US$ amount or a
  /// share price.
  final bool decimal;

  static final _trailing = RegExp('[+−×÷]+\$');
  static final _operators = RegExp('[+−×÷]');

  /// Whether a sum is being typed rather than a plain number.
  bool get working => expression.contains(_operators);

  /// What the expression comes to so far; null while it cannot be read.
  double? get value => evaluate(expression);

  /// The decimals the amount is kept to: the currency's
  /// (`Currency.scaleOf`, review 50 6), else two with [decimal]. A digit
  /// past them is not taken, so nothing typed is rounded away unseen.
  final int scale;

  /// The amount to keep, in minor units of [scale] (whole NT$, or
  /// cents with [decimal]), or why there is none: a sum left open, such
  /// as 120+, counts what was typed; one that divides by zero, comes to
  /// less than zero or more than 999,999,999 is refused, never changed
  /// into another amount.
  AmountResult get amount =>
      evaluateAmount(expression.replaceAll(_trailing, ''), scale: scale);

  /// [amount] for a caller that cannot refuse: whole units, or two
  /// decimals with [decimal]; a refused amount becomes 0, or the limit
  /// when it is too large. The calculator sheet uses [amount] instead,
  /// so what it shows is what it keeps.
  num get result {
    final minor = switch (amount) {
      AmountOk(:final minor) => minor,
      AmountRefused(problem: AmountProblem.tooLarge) => maxMinorUnits(scale),
      AmountRefused() => 0,
    };
    return scale == 0 ? minor : minor / BigInt.from(10).pow(scale).toInt();
  }

  /// Takes one key: a digit, `00`, `000`, `.`, an operation, `C` to clear
  /// or `⌫` to take back the last.
  void press(String key) {
    switch (key) {
      case 'C':
        expression = '';
      case '⌫':
        if (expression.isNotEmpty) {
          expression = expression.substring(0, expression.length - 1);
        }
      case '+' || '−' || '×' || '÷':
        if (expression.isEmpty) return;
        final last = expression[expression.length - 1];
        final trimmed = '+−×÷'.contains(last)
            ? expression.substring(0, expression.length - 1)
            : expression;
        expression = '$trimmed$key';
      case '.':
        // One point to a number, and only where decimals are kept.
        final number = expression.split(_operators).last;
        if (scale == 0 || number.contains('.')) return;
        expression += number.isEmpty ? '0.' : '.';
      default:
        // No more decimals than the amount is kept to (review 50 6).
        final number = expression.split(_operators).last;
        final point = number.indexOf('.');
        if (point >= 0 && number.length - point - 1 + key.length > scale) {
          return;
        }
        if (expression.length < 18) expression += key;
    }
  }
}
