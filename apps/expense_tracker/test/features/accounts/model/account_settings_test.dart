import 'dart:io';

import 'package:expense_tracker/src/app/saved_choices.dart';
import 'package:expense_tracker/src/features/accounts/model/account_settings.dart';
import 'package:expense_tracker/src/features/accounts/model/milestones.dart';
import 'package:flutter_test/flutter_test.dart';

/// 改目標 is kept on this phone, and heard by the page of the net worth.
void main() {
  late Directory directory;
  setUp(() => directory = Directory.systemTemp.createTempSync('accounts-'));
  tearDown(() => directory.deleteSync(recursive: true));

  Future<SavedChoices> open() async {
    final choices = await SavedChoices.open(directory);
    await choices.saved;
    return choices;
  }

  test('a new book counts every NT\$100,000; another step is back at the '
      'next start', () async {
    final first = await open();
    expect(first.accounts.milestoneStep, 100000);
    var told = 0;
    first.accounts
        .watch(const {AccountTopic.milestones})
        .addListener(() => told++);
    first.accounts
      ..setMilestoneStep(500000)
      ..setMilestoneStep(500000);
    expect(told, 1);
    await first.saved;
    expect((await open()).accounts.milestoneStep, 500000);
  });

  test('a step no ruler can be drawn with reads as the one it starts '
      'with', () async {
    final first = await open();
    first.accounts.setMilestoneStep(500000);
    await first.saved;
    final file = File('${directory.path}/settings/accounts.json');
    for (final broken in ['0', '-100000', '1234', '"many"']) {
      file.writeAsStringSync('{"milestoneStep":$broken}');
      expect(
        (await open()).accounts.milestoneStep,
        Milestones.defaultStep,
        reason: broken,
      );
    }
  });
}
