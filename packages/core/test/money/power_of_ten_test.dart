import 'package:core/money/power_of_ten.dart';
import 'package:test/test.dart';

void main() {
  test('ten to a power, exactly, 1 for none', () {
    expect(
      [
        for (final e in [-1, 0, 1, 2, 3, 18]) powerOfTen(e),
      ],
      [1, 1, 10, 100, 1000, 1000000000000000000],
    );
  });
}
