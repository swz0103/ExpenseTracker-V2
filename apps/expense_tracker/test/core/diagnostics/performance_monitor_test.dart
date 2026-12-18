import 'package:expense_tracker/src/core/diagnostics/performance_monitor.dart';
import 'package:flutter_test/flutter_test.dart';

/// A stopwatch that says a load took [milliseconds]: each load is given
/// the next of the test's; nothing here waits on real time.
final class _Watch implements Stopwatch {
  _Watch(this.milliseconds);

  final int milliseconds;

  @override
  int get elapsedMilliseconds => milliseconds;

  @override
  void start() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late List<int> took;

  /// A monitor of its own, each load taking the next of [took].
  PerformanceMonitor monitor() =>
      PerformanceMonitor.timedBy(() => _Watch(took.removeAt(0)));

  setUp(() => took = []);

  test('before anything is measured the figures are dashes', () {
    final fresh = monitor();
    expect(fresh.figures, (load: '—', frame: '—'));
    expect(fresh.report.first, ('載入帳本', '—'));
  });

  test('a load is timed, and still timed when it fails', () async {
    final timed = monitor();
    took = [12, 340];
    expect(await timed.timeLoad(() async => 42), 42);
    await expectLater(
      timed.timeLoad<void>(() async => throw StateError('no')),
      throwsStateError,
    );
    // The failed load is the last one, and the slowest.
    expect(timed.report.first, ('載入帳本', '最近 340 ms · 最慢 340 ms'));
    expect(timed.figures.load, '340 ms');
  });

  test('only the last twenty loads are kept', () async {
    final timed = monitor();
    // One slow load, then twenty quick ones push it out.
    took = [5000, for (var i = 1; i <= 20; i++) i];
    for (var i = 0; i < 21; i++) {
      await timed.timeLoad(() async {});
    }
    expect(timed.report.first, ('載入帳本', '最近 20 ms · 最慢 20 ms'));
  });

  test('a load of a second or more is told in seconds', () async {
    final timed = monitor();
    took = [1500];
    await timed.timeLoad(() async {});
    expect(timed.figures.load, '1.5 秒');
  });
}
