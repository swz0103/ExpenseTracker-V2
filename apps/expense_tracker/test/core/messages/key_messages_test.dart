import 'package:expense_tracker/src/core/messages/key_messages.dart';
import 'package:flutter_test/flutter_test.dart';

/// D15: what is said of the backups sealed with keys a reset replaced.
void main() {
  test('each place with how many and their dates, and what becomes of '
      'them', () {
    expect(
      KeyWords.oldBackupsFound(
        drive: ['2026/11/20', '2026/11/13'],
        phone: ['2026/11/22'],
      ),
      [
        (
          label: 'Google 雲端硬碟',
          value: '2 份',
          detail: '2026/11/20、2026/11/13\n進垃圾桶，30 天內可救回',
        ),
        (label: '這支手機', value: '1 份', detail: '2026/11/22'),
      ],
    );
    // Review 22 finding 2: the chosen folder and the kept databases too;
    // of more than two, the oldest and the newest.
    expect(
      KeyWords.oldBackupsFound(
        drive: [],
        phone: [],
        folder: ['2026/11/18', '2026/11/11', '2026/11/04'],
        databases: ['2026/10/02'],
      ),
      [
        (label: '備份資料夾', value: '3 份', detail: '2026/11/04 – 2026/11/18'),
        (label: '損毀或舊格式的帳本', value: '1 份', detail: '2026/10/02'),
      ],
    );
    expect(KeyWords.oldBackupsGone(3), '已刪除 3 份舊金鑰的備份');
  });

  test('what the list could not reach, and what it never holds', () {
    const rest = '匯出的檔案和 Google 系統備份請自行刪除';
    expect(KeyWords.oldBackupsRest(driveUnreached: false), rest);
    expect(
      KeyWords.oldBackupsRest(driveUnreached: true, folderUnreached: true),
      '連不上雲端硬碟，那裡的舊備份沒有列出\n'
      '讀不到備份資料夾，那裡的舊備份沒有列出\n'
      '$rest',
    );
  });
}
