import 'package:design/theme.dart';
import 'package:expense_tracker/src/app/demo/preview_services.dart';
import 'package:expense_tracker/src/features/backup/model/backup_settings.dart';
import 'package:expense_tracker/src/features/backup/ui/backup_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/places.dart' show go;

/// The web preview keeps no file: saving one says so, rather than seeming
/// to do nothing.
void main() {
  testWidgets('匯出一份 in the preview says it keeps no file', (tester) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: BackupSection(
              backupManager: DemoBackupManager(),
              preferences: BackupSettings(),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await go(tester, ['^匯出一份']);
    expect(find.textContaining('網頁預覽不會產生檔案'), findsOneWidget);
  });
}
