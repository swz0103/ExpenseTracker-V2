import 'dart:async';
import 'dart:io';

import '../../core/platform/bounded_https.dart';
import '../../core/platform/update_status.dart';
import '../../features/settings/model/app_update.dart';
import 'platform_channel.dart';

/// [UpdatePort] on the phone: dart:io for the two files, and Android's
/// installer through `UpdateHandler.kt`, which checks the file first (size,
/// SHA-256, package name, version code, signing certificate). Only the
/// sideload build has that handler; the play build never makes this port
/// (distribution.dart).
final class AndroidUpdatePort implements UpdatePort {
  const AndroidUpdatePort();

  HttpClient _client() => BoundedHttps.client(userAgent: 'ExpenseTracker');

  /// How long GitHub's answer is waited for, for either file.
  static const answerWait = Duration(seconds: 30);

  /// How long `update.json`, a few hundred bytes, may stop arriving.
  static const infoStall = Duration(seconds: 30);

  /// How long the download may stop arriving before it is given up on.
  static const downloadStall = Duration(minutes: 1);

  /// Where GitHub may send the update's two files on: its own hosts,
  /// over `https` ([BoundedHttps.open] refuses any other redirect).
  static bool _github(Uri to) =>
      to.host == 'github.com' ||
      to.host.endsWith('.github.com') ||
      to.host.endsWith('.githubusercontent.com');

  @override
  Future<String> fetch(Uri url) async {
    final client = _client();
    try {
      final response = await BoundedHttps.open(
        client,
        'GET',
        url,
        allowed: _github,
        wait: answerWait,
      );
      // The status first: a failure's body is not read at all.
      if (response.statusCode != 200) {
        throw HttpRefused(response.statusCode);
      }
      return await BoundedHttps.text(
        response,
        maxUpdateInfoBytes,
        uri: url,
        stall: infoStall,
      );
    } finally {
      client.close(force: true);
    }
  }

  @override
  Future<void> download(
    Uri url,
    File into,
    void Function(int received) progress, {
    required DownloadCancel cancel,
  }) async {
    final client = _client();
    final part = File('${into.path}.part');
    // Stopping closes the connection: a transfer waiting on a stalled
    // network ends now, not at its stall's minute.
    unawaited(cancel.whenAsked.then((_) => client.close(force: true)));
    try {
      if (cancel.asked) throw const HttpException('Download cancelled');
      final response = await BoundedHttps.open(
        client,
        'GET',
        url,
        allowed: _github,
        wait: answerWait,
      );
      if (response.statusCode != 200) {
        throw HttpRefused(response.statusCode);
      }
      // A download that stops arriving for a while is given up on.
      await BoundedHttps.save(
        response,
        part,
        maxApkBytes,
        uri: url,
        stall: downloadStall,
        progress: progress,
      );
      await part.rename(into.path);
    } finally {
      client.close(force: true);
      if (part.existsSync()) await part.delete();
    }
  }

  @override
  Future<UpdateInstall> install(File apk, String sha256) async {
    final outcome = await platformChannel.invokeMethod<String>('installApk', {
      'path': apk.path,
      'sha256': sha256,
      'maxBytes': maxApkBytes,
    });
    return UpdateInstall.values.firstWhere(
      (o) => o.name == outcome,
      // Exception to error data: the installer's answer, a word of its own.
      orElse: () => throw StateError('Unknown install outcome: $outcome'),
    );
  }

  @override
  Future<InstallEnd?> installEnd() async {
    final end = await platformChannel.invokeMethod<String>('installEnd');
    return end == null ? null : InstallEnd.values.byName(end);
  }

  @override
  Future<AfterInstall> afterInstall({required bool? opens}) async {
    final after = await platformChannel.invokeMethod<String>('afterInstall', {
      'wanted': opens,
    });
    return AfterInstall.values.byName(after!);
  }

  @override
  Future<OverlayAccess> overlayAccess() async {
    final access = await platformChannel.invokeMethod<String>('overlayAccess');
    return OverlayAccess.values.byName(access!);
  }

  @override
  Future<bool> askOverlayAccess() async =>
      await platformChannel.invokeMethod<bool>('askOverlayAccess') ?? false;
}
