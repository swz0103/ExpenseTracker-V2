import 'dart:io';

import 'package:storage/storage.dart'
    show StorageProblem, StorageUnavailable, isNoSpace;
import 'package:vault/backup_security.dart';
import 'package:vault/ledger_backup.dart';
import 'package:vault/ledger_vault.dart';

import 'package:design/display/amount.dart' show CountUnit, countOf;
import 'package:design/display/date.dart';
import 'package:design/words/words.dart';

import '../platform/startup_state.dart';
import 'key_messages.dart' show KeyWords;
import 'lock_messages.dart';

/// The words of the ledger's keys, in one place: passwords and their rule,
/// the recovery code, the backup passphrase, resetting the keys, and what
/// a failed unlock or restore says. The rules themselves are the vault's
/// [PasswordPolicy.standard] and [PasswordPolicy.passphrase]; these only
/// say them.
const _policy = PasswordPolicy.standard;
const _passphrasePolicy = PasswordPolicy.passphrase;

/// Under the fields where a password is set.
final passwordRule = _ruleOf(_policy);

/// Under the field where the backup passphrase is set.
final passphraseRule = _ruleOf(_passphrasePolicy);

String _ruleOf(PasswordPolicy rule) => '至少 ${rule.minimumLength} 個字，不能全是數字';

/// Why [password] cannot be set as the password, or null when it can.
String? passwordRefusal(String password) =>
    _refusal(_policy.check(password), _policy.minimumLength);

/// Why [passphrase] cannot be set as the backup passphrase, or null when
/// it can.
String? passphraseRefusal(String passphrase) => _refusal(
  _passphrasePolicy.check(passphrase),
  _passphrasePolicy.minimumLength,
);

String? _refusal(PasswordProblem? problem, int minimumLength) =>
    switch (problem) {
      PasswordProblem.tooShort => _tooShort(minimumLength),
      PasswordProblem.allDigits => _allDigits,
      PasswordProblem.common => _common,
      PasswordProblem.recoveryCode => _recoveryCode,
      null => null,
    };

String _tooShort(int minimumLength) => '至少要 $minimumLength 個字';

const _allDigits = '不能全是數字，請加上文字或符號';

const _common = '太多人用，很容易猜到，請換一個';

const _recoveryCode = '不能用救援碼當備份密碼，請換一個';

/// What a password, passphrase or key change that failed says, by its
/// kind: the current password typed wrong, or a new one against the rule.
/// One not foreseen gets general words; the caller notes it for
/// diagnostics.
String describeKeyProblem(Object error) => switch (error) {
  KeyringException(error: KeyringError.wrongSecret) => '目前的密碼不正確',
  KeyringException(
    error: KeyringError.weakPassword,
    passwordProblem: final problem,
    minimumLength: final minimum,
  ) =>
    switch (problem) {
      PasswordProblem.allDigits => _allDigits,
      PasswordProblem.common => _common,
      PasswordProblem.recoveryCode => _recoveryCode,
      _ => _tooShort(minimum ?? _policy.minimumLength),
    },
  _ => KeyWords.notDoneTryAgain,
};

/// The words for a change the keys refused ([KeyringException]), or null
/// for any other failure.
String? keyRefusal(Object error) =>
    error is KeyringException ? describeKeyProblem(error) : null;

/// What to tell the person when opening the ledger, or restoring a
/// backup, failed with [error]: by its kind, in words, never an internal
/// code. [recovery] when the recovery code (or backup passphrase) was
/// typed rather than the password. Null for one not foreseen, which the
/// caller notes for diagnostics and words itself.
String? describeUnlockFailure(Object error, {required bool recovery}) =>
    switch (error) {
      BackupException(:final problem) => switch (problem) {
        BackupProblem.invalidFormat => '這個檔案不是完整的備份，可能沒有下載完',
        BackupProblem.unsupportedVersion => '這個備份是較新版本的 App 做的，請先更新 App',
        BackupProblem.authenticationFailed => '備份檔有損壞，沒有還原',
        BackupProblem.targetNotEmpty => '這台手機上已經有帳本了',
        BackupProblem.invalidContent => '這個備份裡有 App 讀不懂的資料，沒有還原',
        BackupProblem.tooLarge =>
          '這個檔案超過 ${LedgerBackup.maxBackupBytes ~/ _gib} GB，'
              '不是 ${Words.appName}的備份',
      },
      // Not tried at all: too many wrong ones came before it.
      UnlockDelayed(:final wait) => LockWords.waitFor(wait),
      // Making the book again on opening, for want of room,
      // a file refused or the database.
      _ when isNoSpace(error) => LockWords.noSpace,
      FileSystemException() => '找不到這個備份檔',
      StorageUnavailable(problem: StorageProblem.damaged) => '帳本檔案已損毀，請從備份還原',
      VaultException(:final problem) => switch (problem) {
        VaultProblem.missingDatabase => '這台裝置上的帳本資料不見了，請從備份還原',
        VaultProblem.missing => '這台手機上還沒有帳本',
        VaultProblem.alreadyExists => '這台手機上已經有帳本了',
        VaultProblem.damagedKeyring => '帳本的金鑰檔損毀，請從備份還原',
        VaultProblem.otherLedger => '這不是這本帳本的金鑰',
        VaultProblem.damagedRestore => '備份沒有通過檢查，帳本維持原狀',
      },
      KeyringException(error: KeyringError.wrongSecret) =>
        recovery ? '救援碼不正確' : '密碼不正確',
      KeyringException(error: KeyringError.invalidFormat) =>
        recovery ? '救援碼的格式不對，請檢查是否少打或打錯字' : '帳本的金鑰檔無法讀取，請從備份還原',
      KeyringException(error: KeyringError.unsupportedVersion) =>
        '這本帳本是較新版本的 App 做的，請先更新 App',
      KeyringException(error: KeyringError.noSuchSlot) =>
        recovery ? '這裡沒有設定備份密碼，請輸入救援碼' : '這本帳本沒有密碼，請改用救援碼',
      KeyringException(error: KeyringError.unknownDevice) =>
        '這台手機還不能用生物辨識打開，請改用密碼',
      KeyringException(error: KeyringError.weakPassword) => describeKeyProblem(
        error,
      ),
      _ => null,
    };

/// What to tell the person when a try on the lock screen failed with
/// [error], as [describeUnlockFailure] says; but a backup being restored
/// ([restore]) for want of room is said as not restored, the book here
/// as it was.
String? describeTry(
  Object error, {
  required bool recovery,
  required bool restore,
}) => restore && isNoSpace(error)
    ? LockWords.restoreNoSpace
    : describeUnlockFailure(error, recovery: recovery);

/// What to tell the person when opening with the fingerprint failed with
/// [error], and whether it is kept as a fault of the fingerprint. A
/// phone not yet enrolled is expected; a phone found full as the book is
/// made again is the opening's, said as such and noted where the book is
/// made; any other failure is the fingerprint's.
({String words, bool kept}) describeDeviceFailure(Object error) =>
    switch (error) {
      KeyringException(error: KeyringError.unknownDevice) => (
        words: LockWords.fingerprintNotYet,
        kept: false,
      ),
      KeyringException() => (words: LockWords.fingerprintFailed, kept: true),
      _ when isNoSpace(error) => (words: LockWords.noSpace, kept: false),
      _ => (words: LockWords.fingerprintStopped, kept: true),
    };

/// [LockWords.noSpace] when [error] is a write refused for want of room
/// on the phone; null for any other failure.
String? describeNoSpace(Object error) =>
    isNoSpace(error) ? LockWords.noSpace : null;

/// What the lock screen says as it opens in [state]: that the phone was
/// found full as the book was being made again, or nothing.
String? describeLocked(StartupState state) => switch (state) {
  Locked(noSpace: true) => LockWords.noSpace,
  _ => null,
};

/// When a backup was taken and how much it holds.
String describeBackup(BackupHeader header) =>
    '${formatYMdHm(header.createdAt.toLocal())} 的備份 · ${heldIn(header.rows)}';

/// Whether [error] is of a backup that opened but is damaged inside, so
/// the rest of it may still be restored (`Startup.restore`'s `salvage`).
bool isDamagedInside(Object error) => switch (error) {
  BackupException(:final problem) => switch (problem) {
    BackupProblem.authenticationFailed ||
    BackupProblem.invalidFormat ||
    BackupProblem.invalidContent => true,
    _ => false,
  },
  _ => false,
};

/// What a backup restored had lost: 「3 筆資料、2 張收據照片讀不出來」. How
/// many photos is not known when the part that lists them is lost itself.
String lossOf(BackupLoss loss) {
  final photos = loss.files;
  final lost = [
    if (loss.rows > 0) '${countOf(loss.rows, CountUnit.entries)}資料',
    if (photos == null)
      '收據照片'
    else if (photos > 0)
      '${countOf(photos, CountUnit.sheets)}收據照片',
  ];
  return '${lost.join('、')}讀不出來';
}

/// What opens the backup [header] describes, said on the restore form.
String restoreNeeds(BackupHeader header) => header.keyring.hasPassword
    ? '輸入那本帳本的密碼或救援碼'
    : header.keyring.hasPassphrase
    ? '要用救援碼或備份密碼打開，不是 App 的密碼'
    : '要用救援碼打開，不是 App 的密碼';

/// A ledger kept before a restore as the chooser names it: when the backup
/// it is was taken, and what it holds; [header] null when it cannot be
/// read.
({String label, String detail}) keptLabel(
  BackupHeader? header, {
  required bool broughtBack,
}) => header == null
    ? (label: '無法讀取的備份', detail: '')
    : (
        label: formatYMdHm(header.createdAt.toLocal()),
        detail: [heldIn(header.rows), if (broughtBack) 'Google 帶回'].join(' · '),
      );

/// The warning before a backup replaces a ledger with more records, or a
/// newer state of the same ledger, over [backupsCompared].
const olderBackupWarning = '目前帳本裡較新的紀錄會被換掉';

/// Both of them, each with what it holds and when it was taken.
List<({String label, String value, String? detail})> backupsCompared(
  BackupHeader backup,
  BackupHeader current,
) => [
  for (final (label, header) in [('目前的帳本', current), ('要還原的備份', backup)])
    (
      label: label,
      value: heldIn(header.rows),
      detail: formatYMdHm(header.createdAt.toLocal()),
    ),
];

/// Whether [backup] would replace [current] with less: an earlier state of
/// the same ledger, or fewer records.
bool backupIsOlder(BackupHeader backup, BackupHeader current) =>
    (backup.keyring.id == current.keyring.id &&
        backup.revision < current.revision) ||
    backup.rows < current.rows;

/// Bytes in a GiB, to say a size in GB.
const _gib = 1024 * 1024 * 1024;

/// Why [secret] cannot be the recovery code of [backup], by how it is
/// written, said before anything is asked; null when it may
/// be. Nothing is tried with it, so no wrong try is counted.
Future<String?> codeProblem(BackupFacts? backup, String secret) async {
  final passphrase = backup?.keyring.hasPassphrase ?? false;
  if (passphrase && !looksLikeRecoveryCode(secret)) return null;
  return switch (await recoveryCodeFault(secret)) {
    null => null,
    final fault => describeTry(fault, recovery: true, restore: true),
  };
}
