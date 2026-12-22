import 'package:core/foundation_values.dart' show YearMonth;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kernel/kernel.dart';
import 'package:ledger_recap/src/feature/recap_module.dart';
import 'package:ledger_recap/src/feature/recap_page.dart';
import 'package:shell/points.dart';

import '../support/fake_frame.dart';
import '../support/screen.dart';

void main() {
  testWidgets('its page is of the month it is opened with; the one before '
      'today with none, or one that is no month', (tester) async {
    final frame = FakeFrame();
    final contributions = Contributions();
    RecapModule.install(
      contributions,
      const ModuleHost(),
      reads: (_) => FakeReads([spent(3, 10)]),
      looks: looksOf(),
    );
    final page = contributions.of(ShellPoints.pages).single;
    expect(page.key, RecapPages.recap);
    late YearMonth opened;
    await onScreen(
      tester,
      Builder(
        builder: (context) {
          YearMonth monthOf(String? id) => (page.build(
            context,
            PageContext(book: frame, edits: frame, nav: frame, id: id),
          ) as RecapPage).month;
          opened = monthOf('2025-12');
          for (final id in [null, '', '2025', '2025-13', '0000-01', 'x-01']) {
            expect(monthOf(id), september, reason: '$id');
          }
          return const SizedBox();
        },
      ),
    );
    expect(opened, YearMonth(2025, 12));
  });
}
