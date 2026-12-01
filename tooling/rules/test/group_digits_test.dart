import 'package:rules/src/engine.dart';
import 'package:rules/src/rules/usage.dart';
import 'package:test/test.dart';

const _app = 'apps/expense_tracker/lib';

void main() {
  const rule = GroupDigitsByHand();
  List<Violation> run(Map<String, String> sources) =>
      rule.check(Project(sources));

  test('flags groupDigits outside the display layer, once a call', () {
    final v = run({
      '$_app/src/features/a/ui/page.dart':
          r"String f(int v) => '共 ${groupDigits(v)} / ${groupDigits(2)}';",
    });
    expect(v, hasLength(2));
    expect(v.first.ruleId, 'B10-group-digits');
  });

  test('leaves the display layer, shown amounts and other names alone', () {
    expect(
      run({
        '$_app/design_system/display/amount.dart':
            'String groupDigits(int v) => \'\$v\';\n'
            'String spent(int v) => groupDigits(v);\n',
        '$_app/src/core/widgets/shown_amounts.dart':
            'String money(int v) => groupDigits(v);\n',
        '$_app/src/features/a/ui/page.dart':
            'String f(Ledger l, int v) => l.money(v) + x.groupDigits(v);\n',
        'packages/core/lib/money/x.dart':
            'String f(int v) => groupDigits(v);\n',
      }),
      isEmpty,
    );
  });
}
