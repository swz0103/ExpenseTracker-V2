import 'package:design/keys.dart';
import 'package:expense_tracker/src/core/platform/drive_backups.dart';
import 'package:expense_tracker/src/features/lock/ui/views/backup_choosers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// A56, F91: backups on Drive are told and sorted by when they were taken,
/// which their names say, not by when they came there: one kept until the
/// phone was online again came later than the one after it.
void main() {
  DriveFile file(String id, String name, DateTime came) =>
      DriveFile(id, name, came, 2048);

  testWidgets('newest taken first, each by its own time', (tester) async {
    final kept = [
      file('late', '記帳本-20261101-080000000.etbk', DateTime(2026, 11, 5, 9)),
      file('new', '記帳本-20261103-210300000.etbk', DateTime(2026, 11, 3, 21, 4)),
      // One whose name says no time goes by when it came.
      file('other', 'a.etbk', DateTime(2026, 11, 2, 7)),
    ];
    DriveFile? chosen;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  chosen = await chooseDriveBackup(context, kept),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final times = [
      for (final e
          in find
              .textContaining('2026/11/', findRichText: true)
              .evaluate()
              .map((e) => e.widget)
              .whereType<RichText>())
        e.text.toPlainText(),
    ];
    expect(times, hasLength(3));
    expect(times[0], contains('2026/11/3 '));
    expect(times[1], contains('2026/11/2 '));
    expect(times[2], contains('2026/11/1 '));
    await tester.tap(find.byKey(Keys.choice(2)));
    await tester.pumpAndSettle();
    expect(chosen?.id, 'late');
  });
}
