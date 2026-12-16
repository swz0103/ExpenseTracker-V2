import 'package:expense_tracker/src/core/platform/uptime.dart';
import 'package:flutter_test/flutter_test.dart';

/// Review 139 LOW-3: the trash is told whether the uptime is the phone's
/// or this run of the app standing in.
void main() {
  tearDown(AppUptime.reset);

  test('the phone not read: this run stands in, not told', () async {
    AppUptime.reset();
    final now = AppUptime.told();
    expect(now.told, isFalse);
    expect(now.boot, startsWith('run-'));
  });

  test('read from the phone: its start and uptime, told', () async {
    AppUptime.use(() async => (boot: 'boot-7', up: const Duration(days: 3)));
    await AppUptime.read();
    final now = AppUptime.told();
    expect(now.told, isTrue);
    expect(now.boot, 'boot-7');
    expect(now.up, greaterThanOrEqualTo(const Duration(days: 3)));
  });

  test('the phone failing to tell: not told', () async {
    AppUptime.use(() async => throw StateError('no uptime'));
    await AppUptime.read();
    expect(AppUptime.told().told, isFalse);
  });
}
