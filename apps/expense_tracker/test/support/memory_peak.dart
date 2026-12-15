import 'dart:async';
import 'dart:io';
import 'dart:isolate' as isolates show Isolate;
import 'dart:isolate' show ReceivePort, SendPort;

import 'package:vm_service/vm_service.dart';
import 'package:vm_service/vm_service_io.dart';

/// The most memory one piece of work took above where it started: the
/// heap of the isolate group in use (live and not yet collected, the
/// workers' own among it: one isolate group shares one heap) and the
/// process's RSS, each the highest seen while it ran less the figure
/// just before it, after a full collection. Read every few milliseconds
/// by an isolate of its own, so the work's isolate being busy never
/// leaves a gap in what is seen.
typedef MemoryPeak = ({int heapMb, int rssMb});

/// Runs [work] and answers the most memory it took ([MemoryPeak]),
/// read through the VM service at [uri] for the isolate group of
/// [isolate] (`Service.getIsolateId`).
Future<(T, MemoryPeak)> peakOf<T>(
  Uri uri,
  String isolate,
  Future<T> Function() work,
) async {
  final vm = await vmServiceConnectUri(uri.toString());
  final String group;
  final int heapBefore;
  try {
    // Collected first, so what is left of earlier work is not counted.
    final profile = await vm.getAllocationProfile(isolate, gc: true);
    heapBefore = profile.memoryUsage!.heapUsage!;
    group = await _groupOf(vm, isolate);
  } finally {
    await vm.dispose();
  }
  final rssBefore = ProcessInfo.currentRss;
  final answers = ReceivePort();
  final stop = Completer<SendPort>();
  final peaks = Completer<List<int>>();
  answers.listen((message) {
    if (message is SendPort) stop.complete(message);
    if (message is List<int>) peaks.complete(message);
  });
  await isolates.Isolate.spawn(_sample, (
    uri: uri.toString(),
    group: group,
    answers: answers.sendPort,
  ));
  final stopping = await stop.future;
  try {
    final done = await work();
    stopping.send(null);
    final [heap, rss] = await peaks.future;
    return (
      done,
      (heapMb: (heap - heapBefore) >> 20, rssMb: (rss - rssBefore) >> 20),
    );
  } finally {
    stopping.send(null);
    answers.close();
  }
}

/// The id of the isolate group [isolate] is of.
Future<String> _groupOf(VmService vm, String isolate) async {
  for (final ref in (await vm.getVM()).isolateGroups!) {
    final group = await vm.getIsolateGroup(ref.id!);
    if (group.isolates!.any((i) => i.id == isolate)) return ref.id!;
  }
  throw StateError('no isolate group holds $isolate');
}

/// The sampler: the highest heap of the group and RSS of the process
/// seen, every 5 ms, until told to stop; then both, sent back.
Future<void> _sample(({String uri, String group, SendPort answers}) to) async {
  final vm = await vmServiceConnectUri(to.uri);
  final stop = ReceivePort();
  var heap = 0;
  var rss = 0;
  var running = true;
  stop.listen((_) => running = false);
  to.answers.send(stop.sendPort);
  while (running) {
    final usage = await vm.getIsolateGroupMemoryUsage(to.group);
    final now = ProcessInfo.currentRss;
    if (usage.heapUsage! > heap) heap = usage.heapUsage!;
    if (now > rss) rss = now;
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  to.answers.send([heap, rss]);
  stop.close();
  await vm.dispose();
}
