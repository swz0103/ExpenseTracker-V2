import 'package:core/time/work_slice.dart';
import 'package:test/test.dart';

void main() {
  test('a slice of work leaves the rest of a 60 Hz frame to drawing', () {
    const frame = Duration(microseconds: 1000000 ~/ 60);
    expect(workSlice, greaterThan(Duration.zero));
    expect(workSlice * 2, lessThanOrEqualTo(frame));
  });
}
