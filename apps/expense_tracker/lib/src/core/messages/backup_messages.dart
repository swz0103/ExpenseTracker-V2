import 'package:design/words/words.dart';
import 'package:design/setting_topic.dart';

import '../platform/drive_backups.dart';
import 'problem_messages.dart';

/// The words of the backup settings, in one place.
abstract final class BackupWords {
  /// No backup has been made yet.
  static const none = '還沒有備份';

  /// Neither way of backing up is on.
  static const noAutoBackup = '沒有自動備份';

  /// The two ways of backing up, short: on 設定's backup card, and
  /// the folder card's row.
  static const driveShort = '雲端硬碟';
  static const folderShort = '資料夾';

  /// A way of backing up on the settings card that is not set:
  /// 「資料夾未設定」 (once a bare 「! 資料夾」). One set is ticked.
  static String wayOff(String way) => '$way未設定';

  /// Asked before a restore from another backup, and its yes.
  static const restoreAsk = '從備份還原？';
  static const restoreAskBody = '目前的帳本會先留一份備份';
  static const restoreChoose = '選擇備份';

  /// Asked before backups to Google Drive stop, and what stays.
  static const driveStopAsk = '不再備份到 Google 雲端硬碟？';
  static const driveStopBody = '已經在雲端的備份會留著';

  /// Asked before backups to the phone's folder stop, and what stays.
  static const folderStopAsk = '停止自動備份到手機？';
  static const folderStopBody = '資料夾裡的備份會留著';

  /// What stops a way of backing up: red, as it cannot be undone.
  static const stop = '停止';

  /// Google Drive: the person did not allow access.
  static const driveNotAllowed = '沒有取得 Google 雲端硬碟的權限';

  /// Google Drive could not be reached.
  static const driveOffline = '連不上 Google，請稍後再試';

  /// Google's sign-in gave no answer.
  static const driveNoAnswer = 'Google 沒有回應，請再試一次';

  /// Drive refused or failed a request: its answer is in the
  /// diagnostics, never said.
  static const driveRefused = 'Google 雲端硬碟沒有接受這次的要求';

  /// The Google account a Drive card's backups go to.
  static const account = '帳號';

  /// A diagnostics heading: asking Google which account is linked.
  static const accountLookup = 'Google 帳號';

  /// Backups with the receipt photos go on any network
  /// (Preferences.photosOnWifi off).
  static const photosAnyNetwork = '任何網路都一起備份';

  /// The switch that keeps backups with the photos to Wi-Fi, and what
  /// turning it off means.
  static const photosOnWifi = '只用 Wi-Fi 上傳照片';
  static const photosOnWifiOff = '關閉時行動網路也會上傳，可能用掉較多流量';

  /// The folder on Google Drive the backups go into, and how the names of
  /// the backups in the phone's folder start: the person sees both, and
  /// the backups already there carry them (`BackupRules`). Marks, not
  /// [Words.appName]: they stay as they are whatever the app is called.
  static const driveFolder = '記帳本備份';
  static const phoneNameStart = '$backupMark-';

  /// What a backup's name in the phone's folder starts with, before the
  /// time it was taken (`EncryptedBackupManager` writes it, and
  /// [phoneNameStart] finds it): a mark, as [driveFolder] is.
  // Exception to shared words: a mark the backups already there carry.
  static const backupMark = '記帳本';

  /// The phone's folder chosen for backups no longer lets the app write
  /// (`FolderDenied`), and the button that opens the chooser again.
  static const folderDenied = '沒有這個資料夾的存取權，請重新選擇';
  static const chooseFolderAgain = '重新選擇';

  /// A restore from another backup that did not start.
  static const restoreNotStarted = '沒有開始還原';

  /// 匯出一份: the button, the step named in the error log, what is said
  /// once saved (with the recovery code to type, for a ledger without a
  /// password) or when it failed, and why the recovery code is shown.
  static const exportOne = '匯出一份';
  static const exportStep = '匯出備份';
  static const exported = '已匯出備份檔';
  static const exportedUseCode = '已匯出備份檔，還原時輸入你抄下的救援碼';
  static const exportFailed = Words.exportFailed;
  static const codeForExport = '在新手機還原這份備份時要輸入它';
  static const codeReplaced = '之前的救援碼不再適用';

  /// The heading over the two backups made by hand.
  static const byHand = '手動';

  /// Under them: the backups the app keeps on the phone, which go only
  /// with the app.
  static String ownBackups(int count, String size) =>
      '手機裡還自動留著 $count 份（$size）';

  /// Google Drive: the card, linking it, the photos, and stopping.
  static const drive = 'Google 雲端硬碟';
  static const driveLinked = '已備份到雲端硬碟，之後有變動每天一次';
  static const driveNotLinked = '沒有連結 Google 雲端硬碟';
  static const codeForDrive = '在新手機還原雲端硬碟上的備份時要輸入它';
  static const backupFailed = '備份失敗';
  static const photosAdded = '已連同收據照片備份到雲端硬碟';

  /// Backups by themselves that did not go, said once at the start or on
  /// coming back: the app's own, to Google Drive, to the phone's folder.
  static const weeklyFailed = '每週自動備份沒有完成，可以到「設定」手動備份';
  static const driveFailed = '沒有備份到 Google 雲端硬碟，可以到「設定」重新連結';
  static const phoneFailed = '沒有備份到手機資料夾，可以到「設定」重新選擇';

  /// The photos turned on off Wi-Fi: the backup with them waits for it.
  static const photosWaitWifi = '下次在 Wi-Fi 下打開 App 時，會連同收據照片備份';
  static const driveStopped = '已停止雲端硬碟備份';
  static const lastBackup = '上次備份';
  static const backingUp = '備份中…';

  /// The card's row that sends one at once, and under it when the last
  /// went, null for never, and that one goes by itself each day.
  static const backUpNow = '現在備份';
  static const driveSent = '已備份到雲端硬碟';
  static String driveDaily(String? last) =>
      '${last == null ? none : lastAt(last)} · 每天自動一次';
  static const photos = '收據照片';
  static const photosOnWifiOnly = '連 Wi-Fi 時一起備份';

  /// The phone's folder: the card and the panel before the chooser, the
  /// rules it says (first, and when Android refused the place), and what
  /// came of it.
  static const toFolder = '存到資料夾';
  static const folderRules = '選「文件（Documents）」或裡面的資料夾。「下載」和最外層不能選。';
  static const chooseFolder = '選資料夾';
  static const folderRefused = '這個位置不能用。請進到「文件（Documents）」裡，再按「使用這個資料夾」。';
  static const chooseAgain = '重新選';
  static String folderBackedUp(String folder, {required bool daily}) =>
      '已備份到「$folder」，之後${daily ? everyDay : everyWeek}自動備份';
  static const folderStep = '手機資料夾備份';
  static const folderFailed = '沒有備份到手機資料夾';
  static const folderStopped = '已停止備份到手機資料夾';

  /// How often the folder is written to, and its last try failing.
  static const howOften = '多久一次';
  static const lastFailed = '上次沒有成功';
  static const everyDay = '每天';
  static const everyWeek = '每週';

  /// 上次備份's card: when it was ([at]), or how many days ago.
  static String lastAt(String at) => '上次 $at';
  static String daysWithout(String days) => '已經 $days沒備份';

  /// One way of backing up that has not got through: for how many [days],
  /// not once yet, or noted after the phone's clock.
  static String wayDaysWithout(String way, String days) =>
      '$way${daysWithout(days)}';
  static String wayNone(String way) => '$way$none';
  static String wayAhead(String way) => '$way：$checkClock';

  /// Why Google Drive got none: the backup carries the photos, which go up
  /// only on Wi-Fi.
  static const photosWaiting = '收據照片在等 Wi-Fi';

  /// 上次備份's card when the last backup was noted after the phone's
  /// clock: how long ago is not known.
  static const checkClock = '請檢查手機時間';

  /// 首頁's reminder while neither way of backing up is on: the
  /// ledger is only on this phone. A tap opens 備份與還原; it can be
  /// closed for good, and goes once a way is on.
  static const nudgeTitle = '還沒設定雲端硬碟或資料夾備份';
  static const nudgeDetail = '帳本只存在這支手機，點這裡設定';
  static const nudgeClose = '不再提醒備份';

  /// A card read out: its [small] line, then its [big] one.
  static String heroLabel(String small, String big) => '$small，$big';
}

/// What search finds in BackupSection: each setting's name and the other
/// words a person may type for it, marking the card that section builds.
abstract final class BackupTopics {
  static const drive_ = SettingTopic(
    '雲端硬碟備份',
    words: ['Google', '雲端', BackupWords.photos, 'Wi-Fi'],
  );

  static const folder = SettingTopic(
    BackupWords.folderStep,
    words: [BackupWords.folderShort],
  );

  static const export = SettingTopic(BackupWords.exportStep, words: ['備份檔']);

  static const restore = SettingTopic('從備份還原', words: [Words.restore, '換手機']);
}

/// What the person is told of [error], a Drive request that did not go
/// through, here or as a backup is restored: what to do, or that Drive
/// refused, its answer kept for the diagnostics rather than said.
String driveNote(DriveException error) => switch (error.problem) {
  DriveProblem.notAllowed => BackupWords.driveNotAllowed,
  DriveProblem.offline => BackupWords.driveOffline,
  DriveProblem.noAnswer => BackupWords.driveNoAnswer,
  DriveProblem.refused => failureNote(BackupWords.driveRefused),
};
