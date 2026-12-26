/// A sum to turn into another currency: [hundredths] of NT$ into [code],
/// or, turned [back], of [code] into NT$.
final class Exchange {
  const Exchange({
    required this.code,
    this.hundredths = 100000,
    this.back = false,
  });

  /// The foreign currency of the two.
  final String code;

  /// The sum in hundredths, whatever its currency: turned round, 1,000
  /// stays 1,000.
  final int hundredths;
  final bool back;

  double get sum => hundredths / 100;

  /// The sum in the other currency, one unit of the foreign one being
  /// worth [worth] in NT$.
  double at(double worth) => back ? sum * worth : sum / worth;

  Exchange into(String code) =>
      Exchange(code: code, hundredths: hundredths, back: back);

  Exchange of(int hundredths) =>
      Exchange(code: code, hundredths: hundredths, back: back);

  Exchange turned({bool? back}) =>
      Exchange(code: code, hundredths: hundredths, back: back ?? !this.back);

  @override
  bool operator ==(Object other) =>
      other is Exchange &&
      other.code == code &&
      other.hundredths == hundredths &&
      other.back == back;

  @override
  int get hashCode => Object.hash(code, hundredths, back);
}
