import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/check_bench.dart';

// The shape bench_test.dart writes to build/integration_response_data.json.
const _sample = <String, dynamic>{
  'entries': 3600,
  'load_ms': 15,
  'memory_mb': 232,
  'save': {'average_frame_build_time_millis': 1.8, 'frame_count': 12},
};

void main() {
  test('figures within their limits pass', () {
    final findings = checkBench(_sample, {
      'load_ms': 30,
      'memory_mb': 470,
      'save.average_frame_build_time_millis': 4,
    });
    expect(findings.where((f) => f.failed), isEmpty);
  });

  test('a figure above its limit fails and is named', () {
    final findings = checkBench(_sample, {'load_ms': 10});
    expect(findings.single.exceeded, isTrue);
    expect(findings.single.toString(), 'load_ms: 15 > 10');
  });

  test('a figure equal to its limit passes', () {
    expect(checkBench(_sample, {'load_ms': 15}).single.failed, isFalse);
  });

  test('a missing figure fails instead of passing silently', () {
    final findings = checkBench(_sample, {
      '100k_load_ms': 1700,
      'save.nothing': 1,
    });
    expect(findings.every((f) => f.missing && f.failed), isTrue);
  });

  test('dotted keys only descend into nested maps', () {
    expect(readFigure(_sample, 'save.frame_count'), 12);
    expect(readFigure(_sample, 'load_ms.deeper'), isNull);
  });

  test('a save frame of several saves is gated on its median', () {
    // bench_test.dart's saveFrames: one slow save among seven (5.5 ms, as
    // run 46788812933's single frame) no longer decides the figure, but a
    // median over the limit still fails.
    Map<String, dynamic> saves(double median) => {
      'save': {
        'average_frame_build_time_millis': median,
        'frame_count': 7,
        'runs': 7,
        'clean_runs': 6,
        'judged_on': 'clean',
        'run_build_ms': [2.3, 1.9, median, 5.5, 2.0, 2.2, 2.1],
        'run_contended': [false, false, false, true, false, false, false],
      },
    };
    const limit = {'save.average_frame_build_time_millis': 4};
    expect(checkBench(saves(2.1), limit).single.failed, isFalse);
    expect(checkBench(saves(4.2), limit).single.exceeded, isTrue);
    // Only the median is a figure; the per-save list is not read as one.
    expect(readFigure(saves(2.1), 'save.run_build_ms'), isNull);
  });

  test('the save frame limits stay gated at every book size', () {
    final limits = jsonDecode(
      File('test/perf/thresholds.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    for (final book in ['', '10k_', '100k_']) {
      expect(
        limits['${book}save.average_frame_build_time_millis'],
        isA<num>(),
        reason: '${book}save',
      );
    }
  });

  test('the committed thresholds are all positive numbers, but for counts '
      'of work that must not be done', () {
    final limits = jsonDecode(
      File('test/perf/thresholds.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    expect(limits, isNotEmpty);
    for (final entry in limits.entries) {
      expect(entry.value, isA<num>(), reason: entry.key);
      // A count of whole comparisons an opening ran (R138-1): none.
      if (entry.key.endsWith('_compares')) {
        expect(entry.value, 0, reason: entry.key);
        continue;
      }
      expect(entry.value as num, greaterThan(0), reason: entry.key);
    }
  });

  test('the first screen and the comparison an opening saves are gated at '
      'every book size (PRF-10, R138-1)', () {
    final limits = jsonDecode(
      File('test/perf/thresholds.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    for (final book in ['', '10k_', '100k_']) {
      expect(limits['${book}first_screen_ms'], isA<num>(), reason: book);
      expect(limits['${book}reopen_compares'], 0, reason: book);
    }
    // A larger book never has the tighter limit (review 142 LOW-6).
    final screens = [
      for (final book in ['', '10k_', '100k_'])
        limits['${book}first_screen_ms'] as num,
    ];
    expect(screens, orderedEquals([...screens]..sort()));
    // A second opening that compared the whole book fails the bench.
    expect(
      checkBench({'reopen_compares': 1}, {'reopen_compares': 0}).single.failed,
      isTrue,
    );
    expect(
      checkBench({'reopen_compares': 0}, {'reopen_compares': 0}).single.failed,
      isFalse,
    );
  });

  test('the first-open journal rebuild at 100k is gated, time and hold', () {
    final limits = jsonDecode(
      File('test/perf/thresholds.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    // Written by integration_test/bench_test.dart as `key('journal_...')`.
    expect(limits, contains('100k_journal_rebuild_ms'));
    expect(limits, contains('100k_journal_rebuild_held_ms'));
  });

  test('review 142 LOW-6: the bench opens the book for the first screen '
      'last, after the backup and the memory read after it', () {
    final bench = File('integration_test/bench_test.dart').readAsStringSync();
    final body = bench.substring(0, bench.indexOf('Future<void> firstScreen('));
    final at = body.indexOf('await firstScreen(');
    expect(at, greaterThan(body.indexOf("key('memory_peak_after_backup_mb')")));
    expect(at, greaterThan(body.indexOf("key('keep_one_max_us')")));
  });
}
