/// What a progress bar or ring is read as, before its percent, so a
/// screen reader never starts with a bare number.
abstract final class ProgressWords {
  static const instalmentsPaid = '分期已繳';
  static const used = '已用';
  static const repaid = '已還';
  static const downloading = '下載中';
  static const installing = '安裝中';

  /// Read out while a page or the app's first frame waits.
  static const loading = '載入中';
}
