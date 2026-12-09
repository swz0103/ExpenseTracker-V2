import 'package:domain/investments.dart';
import 'package:test/test.dart';

void main() {
  test("a price line keeps its closes and which points are months' "
      'averages', () {
    final day = DateTime.utc(2026, 1, 1);
    final line = PriceLine([(day, 10.5)], averages: {day});
    expect(line.single, (day, 10.5));
    expect(line.averages, {day});
    expect(PriceLine.none, isEmpty);
    expect(PriceLine.none.averages, isEmpty);
    expect(() => line.add((day, 1)), throwsUnsupportedError);
  });
}
