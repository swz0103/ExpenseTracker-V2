import 'package:design/words/words.dart';

import 'backup_messages.dart';
import 'problem_messages.dart' show failureNote;

/// The words of the key settings and the screens about keys.
abstract final class KeyWords {
  static const setPassword = '設定密碼';
  static const changePassword = '變更密碼';
  static const currentPassword = '目前的密碼';
  static const newPassword = '新密碼';
  static const again = '再輸入一次';
  static const mismatch = '兩次輸入的新密碼不一樣';
  static const set = Words.settings;
  static const change = '變更';
  static const passwordSet = '已設定密碼';

  /// The first password set, but its recovery code could not be made:
  /// said instead of [passwordSet], so it is not missed.
  static const passwordSetNoCode = '已設定密碼，救援碼沒有產生，請點「$recoveryCode」再產生';
  static const passwordChanged = '密碼已變更，之前的備份仍用舊密碼打開';

  /// 安全's cards: the password (none yet, or set), the recovery code,
  /// and locking now.
  static const password = Words.password;
  static const isSet = '已設定';
  static const recoveryAbout = '忘記密碼、換手機用';
  static const lockNow = '現在鎖上';
  static const lockNowAbout = '回到解鎖畫面';

  static const passwordFirstWhy = '忘記密碼時要用它打開帳本';
  static const passwordBelowRule = '目前的密碼太短或太簡單，建議變更';

  static const recoveryConfirm = '換一組新的救援碼？';
  static const recoveryConfirmBody = '舊的救援碼只剩之前的備份能用';
  static const replace = '更換';
  static const notReplaced = '沒有換成';

  /// A key step that failed for a reason not foreseen, recorded in the
  /// ErrorLog by the caller: with where its details are.
  static final notDone = failureNote(notDoneTryAgain);

  /// A change of the keys, or of the fingerprint, that did not finish
  /// for a reason not foreseen.
  static const notDoneTryAgain = '沒有完成，請再試一次';

  /// The diagnostics heading of a failed unlock or restore not foreseen.
  static const unforeseenHeading = '還原備份';

  static const passphrase = '備份密碼';
  static const passphraseWhy = '只用來打開備份，用幾個不相關的詞組成';
  static const passphraseSet = '已設定備份密碼，之後的備份能用它還原';
  static const passphraseRemove = '不再使用備份密碼？';
  static const passphraseRemoveBody = '之後的備份只能用救援碼還原';
  static const passphraseRemoved = '已停用備份密碼';
  static const remove = '停用';

  /// A backup that opens but is damaged inside.
  static const damagedBackup = '這個備份有損壞';
  static const damagedBackupBody = '有些紀錄讀不出來，可以先還原其餘的';
  static const restoreTheRest = '還原其餘的';

  /// Over what was lost of a backup restored (`lossOf`).
  static const restoredInPart = '已還原，但少了一些';

  static const reset = '重設金鑰';
  static const resetDetail = '密碼或救援碼外流時';
  static const resetWhy =
      '帳本換新鎖，並給你新的救援碼。\n'
      '舊備份仍打得開，完成後會問你要不要刪。\n'
      '生物辨識和備份密碼要重新設定。';
  static const resetDone = '金鑰已重設，請抄下新的救援碼';

  /// Under the lock cover while a lock waits for a reset of the keys:
  /// the ledger stays open until the reset is done.
  static const resettingKeys = '正在重設金鑰，完成後才會鎖上';

  /// A reset of the keys failed while the ledger locked during it: told
  /// at the next unlock, the screen that asked being gone.
  static const resetUndone = '重設途中帳本上鎖，金鑰沒有換。原本的密碼和救援碼照樣能用。';

  /// Why a ledger without a password shows its recovery code.
  static const codeForNewPhone = '從備份還原或換手機時要輸入它';

  /// After a reset: the backups still sealed with the old keys.
  static const oldBackupsTitle = '刪除舊金鑰的備份？';

  /// Why they are asked about at all.
  static const oldBackupsWhy = '舊的密碼或救援碼還打得開它們';

  /// What was found, by where: how many of each, their dates (newest
  /// first) and what becomes of them.
  static List<({String label, String value, String? detail})> oldBackupsFound({
    required List<String> drive,
    required List<String> phone,
    List<String> folder = const [],
    List<String> databases = const [],
  }) => [
    for (final (where, dates, after) in [
      (BackupWords.drive, drive, oldBackupsToTrash),
      (_onPhone, phone, null),
      (_inFolder, folder, null),
      ('損毀或舊格式的帳本', databases, null),
    ])
      if (dates.isNotEmpty)
        (
          label: where,
          value: '${dates.length} 份',
          detail: [_dates(dates), ?after].join('\n'),
        ),
  ];

  static const _onPhone = '這支手機';
  static const _inFolder = '備份資料夾';

  /// The places no new backup could be written to: the old ones there are
  /// all there is, and stay. Null when every place has one.
  static String? oldBackupsKept({
    required bool drive,
    required bool phone,
    required bool folder,
  }) {
    final places = [
      if (drive) BackupWords.drive,
      if (phone) _onPhone,
      if (folder) _inFolder,
    ];
    return places.isEmpty ? null : '${places.join('、')}還沒有新的備份，舊的先留著';
  }

  /// Two dates named; of more, the oldest and the newest.
  static String _dates(List<String> dates) =>
      dates.length <= 2 ? dates.join('、') : '${dates.last} – ${dates.first}';

  /// Under the list: what it could not reach, what has no new backup yet
  /// ([kept]), and what it never holds.
  static String oldBackupsRest({
    required bool driveUnreached,
    bool folderUnreached = false,
    String? kept,
  }) => [
    ?kept,
    if (driveUnreached) oldBackupsUnreached,
    if (folderUnreached) oldBackupsFolderUnreached,
    '匯出的檔案和 Google 系統備份請自行刪除',
  ].join('\n');
  static const oldBackupsGo = '刪除舊備份';

  /// What becomes of the old backups on Drive (decided: the Drive trash,
  /// recoverable until Drive empties it).
  // Exception to glossary: Google Drive calls its own trash this.
  static const oldBackupsToTrash = '進垃圾桶，30 天內可救回';
  static const oldBackupsUnreached = '連不上雲端硬碟，那裡的舊備份沒有列出';
  static const oldBackupsFolderUnreached = '讀不到備份資料夾，那裡的舊備份沒有列出';
  static String oldBackupsGone(int count) => '已刪除 $count 份舊金鑰的備份';

  static const newPasswordTitle = '設定新密碼';

  static const noPassword = '不用密碼';
  static const noPasswordConfirm = '不用密碼？';
  static const noPasswordConfirmBody = '拿到這支手機的人都看得到帳本';
  static const noPasswordGo = noPassword;

  static const olderBackup = '備份比較舊';
  static const restoreAnyway = '仍要還原';

  static const recoveryOrPassphrase = '救援碼或備份密碼';
  static const recoveryCode = '救援碼';
  static const restoreHint = '選好備份，再輸入它的密碼或救援碼';

  /// The recovery code's own page: what to type, or a backup password
  /// where one was set.
  static const typeRecovery = '輸入救援碼';
  static const typeRecoveryOrPassphrase = '輸入救援碼或備份密碼';
}
