import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/scheduler.dart';

/// How fast this phone runs the app: the last ledger loads and recent
/// frames, shown under 設定 › 關於 › 診斷 so a real phone can be measured.
final class PerformanceMonitor {
  PerformanceMonitor._() : _stopwatch = Stopwatch.new;

  /// A monitor of its own, timing with [stopwatch]: a test's, which says
  /// how long each load took.
  @visibleForTesting
  PerformanceMonitor.timedBy(Stopwatch Function() stopwatch)
    : _stopwatch = stopwatch;

  static final instance = PerformanceMonitor._();

  /// Starts each load's timing.
  final Stopwatch Function() _stopwatch;

  /// The last loads of the ledger, in milliseconds.
  final _loads = <int>[];

  /// The slower of build and raster of each recent frame, in
  /// microseconds.
  final _frames = <int>[];

  /// Starts counting frames.
  void watchFrames() {
    SchedulerBinding.instance.addTimingsCallback((timings) {
      for (final t in timings) {
        final build = t.buildDuration.inMicroseconds;
        final raster = t.rasterDuration.inMicroseconds;
        _frames.add(build > raster ? build : raster);
      }
      if (_frames.length > 600) _frames.removeRange(0, _frames.length - 600);
    });
  }

  /// Runs one load of the ledger and keeps how long it took.
  Future<T> timeLoad<T>(Future<T> Function() load) async {
    final watch = _stopwatch()..start();
    try {
      return await load();
    } finally {
      _loads.add(watch.elapsedMilliseconds);
      if (_loads.length > 20) _loads.removeAt(0);
    }
  }

  /// The two figures 診斷 shows big: the last load and the frame nine in
  /// ten are drawn within.
  ({String load, String frame}) get figures {
    final frames = [..._frames]..sort();
    return (
      load: _loads.isEmpty
          ? '—'
          : _loads.last >= 1000
          ? '${(_loads.last / 1000).toStringAsFixed(1)} 秒'
          : '${_loads.last} ms',
      frame: frames.isEmpty
          ? '—'
          : '${(frames[frames.length * 9 ~/ 10] / 1000).round()} ms',
    );
  }

  /// What 診斷 lists: a name and a figure.
  List<(String, String)> get report {
    final frames = [..._frames]..sort();
    String ms(int micros) => (micros / 1000).toStringAsFixed(1);
    var loads = '—';
    if (_loads.isNotEmpty) {
      final slowest = _loads.reduce((a, b) => a > b ? a : b);
      loads = '最近 ${_loads.last} ms · 最慢 $slowest ms';
    }
    var drawn = '—';
    if (frames.isNotEmpty) {
      final most = ms(frames[frames.length * 9 ~/ 10]);
      final slow = frames.where((f) => f > 16667).length;
      drawn = '九成在 $most ms 內 · 超過 16 ms 的 $slow 格';
    }
    return [('載入帳本', loads), ('畫面（最近 ${frames.length} 格）', drawn)];
  }
}
