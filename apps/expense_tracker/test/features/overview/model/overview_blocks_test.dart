import 'package:expense_tracker/src/features/overview/model/overview_blocks.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('首頁 ends with 今天 until the person asks for more (2026-12-25)', () {
    final choices = blocksFrom(null);
    expect([for (final c in choices) c.block], OverviewBlock.values);
    expect(
      [
        for (final c in choices)
          if (c.shown) c.block,
      ],
      [OverviewBlock.plan, OverviewBlock.daily],
    );
  });

  test('a kept order reads back, hidden blocks included', () {
    final kept = ['flow', '!market', 'plan'];
    final choices = blocksFrom(kept);
    expect(choices.take(3).toList(), [
      (block: OverviewBlock.flow, shown: true),
      (block: OverviewBlock.market, shown: false),
      (block: OverviewBlock.plan, shown: true),
    ]);
    // Blocks not in the kept order come after, as the app has them.
    expect(choices.skip(3).toList(), [
      (block: OverviewBlock.daily, shown: true),
      (block: OverviewBlock.assets, shown: false),
    ]);
    expect(blocksToKeep(choices).take(3), kept);
  });

  test('unknown or repeated names are left out', () {
    final choices = blocksFrom(['weather', 'flow', '!flow']);
    expect(choices, hasLength(OverviewBlock.values.length));
    expect(choices.first, (block: OverviewBlock.flow, shown: true));
  });
}
