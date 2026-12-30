import 'quiet_failures.dart';

/// What `LifecycleServices` remembers for the whole run of the app, not
/// one opening of the ledger: held above every opening (VaultRoot), so a
/// lock after a while away and the unlock that follows start none of it
/// again. Each of these is meant per run: none is per unlock.
final class ServicesRun {
  ServicesRun(this.quiet);

  /// What ran by itself and failed, told once a run.
  final QuietFailures quiet;

  /// The phone's folder could not be backed up to, and that was said: not
  /// again this run (`LifecycleServices.phoneBackup`).
  var phoneWarned = false;

  /// The newer build offered this run, offered once; then it waits in
  /// 設定 › 關於 (`LifecycleServices.checkUpdate`).
  int? offered;

  /// A backup left on leaving failed: told when the app is back
  /// (`LifecycleServices.collectOutbox`), not while it is away, even when
  /// it locked meanwhile and the ledger was opened again.
  var backupFailed = false;
}
