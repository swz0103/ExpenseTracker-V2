/// What the error log calls the faults it keeps without a caller naming
/// them itself: those nobody caught, and the steps that go on when they
/// fail (the app carries on with a default, a cache it fetches again or a
/// retry at the next start). Kept under one of these names, each can be
/// seen in 設定 › 關於 › 診斷. They are labels of the log, here so every
/// part of the app can name its step the same way.
abstract final class ErrorSteps {
  /// A fault while a screen was being built, laid out or drawn.
  static const screenError = '畫面錯誤';

  /// A fault nothing caught, outside the drawing of a screen.
  static const unforeseenError = '未預期的錯誤';

  /// A fault the Dart runtime reports for the whole isolate.
  static const isolateError = '背景執行錯誤';

  /// The error log's own file could not be read or written.
  static const logFile = '診斷紀錄';

  /// The settings file could not be read: the defaults are used.
  static const preferencesRead = '讀取設定';

  /// The settings file could not be written: kept in memory this run.
  static const preferencesWrite = '儲存設定';

  /// A form put aside (暫存) could not be read back.
  static const draft = '暫存的表單';

  /// A receipt photo could not be taken, taken back or kept.
  static const receiptPhoto = '收據照片';

  /// The phone's copy of the market's day lists could not be read or
  /// written: the network is asked instead.
  static const marketCache = '行情快取';

  /// The bank's rate board came back but could not be read: the
  /// rates kept stay.
  static const rateBoard = '讀取匯率牌告';

  /// The phone's copy of past closing prices could not be read or
  /// written: fetched again.
  static const priceHistory = '歷史股價快取';

  /// The exchanges' lists of stocks could not be read for the names a
  /// statement says: the person is asked which stock it is.
  static const stockNames = '讀取股票名稱';

  /// The shares of 過往投資 could not be put through a split: tried again
  /// when the book is next open.
  static const pastSplits = '過往投資的分割';

  /// The backup for the background job could not be written, or the job
  /// noted it could not deliver one (with the place after it).
  static const backgroundBackup = '背景備份';

  /// What comes after [backgroundBackup] when no one place failed but the
  /// job's run itself, as where it could not note what it delivered.
  static const wholeRun = '執行';

  /// The backup waiting for the background job could not be taken away
  /// after a reset of the keys: replaced by the next one written.
  static const outboxEmpty = '清空背景備份';

  /// A leftover file could not be looked at or deleted: tried again at
  /// the next start.
  static const cleanup = '清除暫存檔';

  /// The newest backup's header could not be read: a new one is written.
  static const backupHeader = '讀取備份檔';

  /// A backup chosen on Google Drive could not be downloaded to restore:
  /// the person is told and may choose again.
  static const backupDownload = '下載備份';

  /// Linking Google Drive, or sending a backup there with the photos,
  /// was refused or failed: the person is told and may try again.
  static const driveBackup = '雲端硬碟備份';

  /// Google was not told to revoke the app's access: it can be revoked
  /// from the Google account's settings.
  static const driveRevoke = '撤銷 Google 授權';

  /// Older backups on Drive could not be trashed: tried again after the
  /// next upload.
  static const driveTrim = '清理雲端舊備份';

  /// The phone could not say whether notifications are allowed.
  static const notificationStatus = '通知狀態';

  /// The plan of notifications could not be handed to the phone: handed
  /// again at the next change or start.
  static const notifications = '通知';

  /// The inbox of confirmations from notifications could not be read, or
  /// what it booked was not kept: its items stay for the next time.
  static const inbox = '收件匣';

  /// Whether the phone lets its notices be read could not be asked.
  static const notices = '通知存取權';

  /// A bank's mails could not be read from the person's Gmail.
  static const mail = 'Gmail 讀信';

  /// Purchases heard of could not be booked by themselves.
  static const captures = '刷卡自動入帳';

  /// The chosen calendar could not be brought up to date: tried again at
  /// the next change or start.
  static const calendarSync = '日曆同步';

  /// The app's events could not be taken off a calendar no longer
  /// synced: they stay there for the person to delete.
  static const calendarClear = '清除日曆的提醒';

  /// The phone could not say whether it hides the app in the recents
  /// list, or could not be told to: the app keeps covering itself.
  static const screenPrivacy = '螢幕隱私';

  /// A journal of postings an earlier version kept could not be let go,
  /// or its room given back: tried again at the next opening.
  static const journalLetGo = '分錄清除';

  /// The trash's count of time (TrashClock) could not be kept
  /// beside the book: it goes on from the count kept before, letting go
  /// of less; or the phone's uptime could not be read.
  static const trashExpiry = '最近刪除的保留日';

  /// The app's own folder could not be found as it started: nothing can
  /// open, the failure page says so.
  static const startFolder = '啟動：帳本資料夾';

  /// The phone could not say whether it unlocks with a fingerprint or
  /// face as the app started: the app starts without it.
  static const startDevice = '啟動：生物辨識解鎖';

  /// The first screen could not be put together.
  static const startScreen = '啟動：第一個畫面';

  /// The phone's SQLite is built without threads, so a backup's read on
  /// a worker is not kept apart from the app's own.
  static const storeThreading = '啟動：資料庫執行緒模式';

  /// The copy of a book kept before its upgrade could not be written, or
  /// the person went on without it.
  static const upgradeBackup = '升級前備份';

  /// The fingerprint of the rows set aside last told could not be read
  /// or kept: the notice is given again.
  static const quarantineNotice = '隔離提示';

  /// A backup of keys a reset replaced could not be listed or taken away.
  static const oldKeyBackups = '舊金鑰的備份';

  /// Rows of the book set aside as it opened, how many (no contents).
  /// The ledger's file found damaged, set aside for a backup.
  static const bookDamaged = '帳本檔案損毀';

  /// The ledger's file made again from its records, its journal's tables
  /// found damaged.
  static const journalRebuilt = '分錄重建';

  /// The note that the journal's tables were found damaged, so
  /// the next opening makes the book again, could not be written (the
  /// book is still made again now), or could not be let go of once the
  /// book was made again (the next opening makes it again).
  static const journalDamagedNote = '分錄損毀標記';

  /// The ledger's file, made again from its records, could not be
  /// opened just then: it is kept, and the lock screen opens it again.
  static const rebuiltNotOpened = '重建後打開帳本';

  /// Making the ledger's file again from its records failed before
  /// the copy was put in place (a disk full, say): the file is kept as
  /// it was, and made again at the next opening.
  static const salvageNotMade = '重建帳本未完成';

  /// The second worker a large book's opening decodes half its entries
  /// on could not be started, or failed: the book opened all the same,
  /// that half decoded on the first.
  static const openingHelper = '打開帳本：第二個工作執行緒';

  /// The note that records were kept in the ledger's file could
  /// not be written as a write was kept: the write stands, and the note
  /// is tried again at the next write and the next opening.
  static const recordsKeptNote = '帳本寫入標記';

  /// A close or rate fetched that was doubted and set aside.
  static const doubtfulQuote = '可疑的行情';

  /// The book could not be opened, as the lock screen or the app's start
  /// opened it.
  static const bookOpen = '打開帳本';

  /// A record book step 9 could not read as it put old shapes right:
  /// left as it is, for the opening to read or set aside.
  static const oldShapes = '自動修正舊資料';

  // The steps below each say what the person was doing, or what the app
  // did for them, when it failed.

  /// The home-screen shortcuts could not be listened for.
  static const quickActions = '捷徑';

  /// The diagnostics could not be downloaded as a file.
  static const logExport = '下載診斷紀錄';

  /// The components' licenses could not be read for 開源授權.
  static const licenses = '開源授權';

  /// The phone could not say whether its network is metered.
  static const networkStatus = '網路狀態';

  /// The book's check of itself could not finish, or found a problem.
  static const bookCheck = '帳本健檢';

  /// The recurring items marked to book themselves could not be booked.
  static const autoBooking = '定期自動入帳';

  /// Receipt photos no entry keeps could not be swept away.
  static const receiptSweep = '清除收據照片';

  /// The weekly backup could not be taken.
  static const weeklyBackup = '每週備份';

  /// The backup to the phone's folder could not be written, or the folder
  /// could not be chosen.
  static const phoneBackup = '手機資料夾備份';

  /// Older backups in the phone's folder could not be listed or taken
  /// away: tried again after the next backup.
  static const phoneTrim = '清理資料夾舊備份';

  /// The copy Android's own backup takes could not be written.
  static const cloudCopy = 'Google 備份';

  /// A backup made by hand (to Drive, with photos or without) failed for
  /// a reason other than Drive's own.
  static const backup = '備份';

  /// A backup could not be exported as a file.
  static const backupExport = '匯出備份';

  /// The header of a copy kept on the phone (Android's backup copy, or a
  /// book kept before a restore) could not be read: listed without it.
  static const keptCopyHeader = '讀取備份標頭';

  /// The file of backups waiting for the background job could not be read.
  static const outboxFile = '備份佇列檔';

  /// Google's access could not be read as the app signed out.
  static const googleAuth = 'Google 授權';

  /// A close or rate kept could not be read, or the kept rows could not
  /// be folded smaller: fetched again, or tried at the next opening.
  static const marketRead = '讀取行情';

  /// A closing price could not be fetched.
  static const closingPrice = '收盤價';

  /// A change could not be written to the book.
  static const bookWrite = '寫入帳本';

  /// The book could not be read again after a write was refused.
  static const bookReload = '重新讀取帳本';

  /// The book could not be made, on a first start without a password.
  static const bookCreate = '建立帳本';

  /// The phone's fingerprint or face could not be enrolled for unlocking.
  static const deviceEnrolment = '生物辨識登記';

  /// The book could not be locked cleanly.
  static const lock = '上鎖';

  /// A reset of the keys that never finished was undone.
  static const keyReset = '重設金鑰';

  /// A step after the keys were reset (the sealed key's name, the mark
  /// that the code was given) failed; the reset stands.
  static const keyResetAfter = '重設金鑰之後';

  /// A recovery code not yet seen could not be read again after an
  /// unlock, or was let go as of other keys.
  static const recoveryUnseen = '尚未顯示的救援碼';

  /// The keyring could not be read to say what the lock screen offers.
  static const keyringRead = '讀取金鑰';

  /// The count of failed unlocks could not be read, kept or cleared, or
  /// the phone's uptime could not be read for it.
  static const unlockAttempts = '解鎖次數';

  /// The clipboard could not be read to clear what the app copied.
  static const clipboardClear = '清除剪貼簿';

  /// A restore skipped photos whose names it would not keep.
  static const restore = '還原備份';

  /// A new recovery code could not be made.
  static const passwordChange = '變更密碼';

  /// The backup's own password could not be taken off.
  static const backupPassphrase = '備份密碼';

  /// A deleted record could not be put back.
  static const trashRestore = '放回刪除的紀錄';

  /// The home-screen widget's figures could not be written.
  static const homeWidget = '桌面小工具';

  /// The phone could not be asked to allow notifications.
  static const notificationPermission = '通知權限';

  /// A test notification could not be sent.
  static const testNotification = '測試通知';
}
