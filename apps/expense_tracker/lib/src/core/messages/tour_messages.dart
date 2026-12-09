/// What the tour of a new ledger says at each of its three stops
/// (shell.dart): where to record, the month's figures, and where backups
/// are set up.
abstract final class TourWords {
  static const recordTitle = '記一筆從這裡開始';
  static const recordDetail = '支出、收入、轉帳都從這顆記';

  static const summaryTitle = '這個月的收支都在這';
  static const summaryDetail = '點眼睛可以先把金額藏起來';

  /// No backup is on for a new ledger (UX-02): the stop says so and where
  /// to turn one on, rather than promising one; Android's own backup
  /// depends on the phone, which the app cannot tell.
  static const backupTitle = '帳本只存在這支手機';
  static const backupDetail = '到「更多 › 設定 › 備份與還原」選雲端硬碟或資料夾，換手機或遺失時才能還原';
}
