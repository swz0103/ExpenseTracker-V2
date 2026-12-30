import 'package:rules/src/engine.dart';
import 'package:rules/src/registry.dart';
import 'package:rules/src/rules/imports.dart';
import 'package:rules/src/rules/owned.dart';
import 'package:rules/src/rules/structure.dart';
import 'package:rules/src/rules/usage.dart';
import 'package:test/test.dart';

const _app = 'apps/expense_tracker/lib';
const _feat = '$_app/src/features';

List<Violation> run(Rule rule, Map<String, String> sources) =>
    rule.check(Project(sources));

void main() {
  test('the registry has the sixteen rules with unique ids', () {
    final ids = [for (final r in allRules) r.id];
    expect(ids.toSet(), hasLength(16));
    expect(
      ids,
      containsAll([
        'A2-feature-isolation',
        'A3-ui-no-data',
        'A4-pure-calc',
        'B2-number-format',
        'B3-clock',
        'B4-calendar-by-hand',
        'B5-owned-values',
        'B7-status-words',
        'B9-text-literals',
        'B10-group-digits',
        'D2-no-part',
        'D3-function-length',
        'D4-function-branches',
        'E1-catch-handled',
        'E2-error-records',
        'C1-tests-exist',
      ]),
    );
  });

  group('A2-feature-isolation', () {
    const rule = FeatureIsolation();
    test('flags relative and package imports of another feature', () {
      final v = run(rule, {
        '$_feat/a/ui/page.dart':
            "import '../../b/model/x.dart';\n"
            "import 'package:expense_tracker/src/features/c/y.dart';\n",
      });
      expect(v, hasLength(2));
      expect(v.first.line, 1);
    });
    test('passes own feature, core and other packages', () {
      expect(
        run(rule, {
          '$_feat/a/ui/page.dart':
              "import '../model/x.dart';\n"
              "import 'package:design/theme.dart';\n"
              "import 'package:flutter/material.dart';\n"
              "import 'dart:async';\n",
        }),
        isEmpty,
      );
    });
  });

  group('A3-ui-no-data', () {
    const rule = UiNoData();
    test('flags data packages and data folders', () {
      final v = run(rule, {
        '$_feat/a/ui/page.dart':
            "import 'package:vault/ledger_vault.dart';\n"
            "import 'package:storage/storage.dart';\n"
            "import '../../../app/android/file_adapter.dart';\n"
            "import '../../../core/ledger/persistence/write_queue.dart';\n",
      });
      expect(v, hasLength(4));
    });
    test('passes core imports and files outside features', () {
      expect(
        run(rule, {
          '$_feat/a/ui/page.dart':
              "import '../../../core/ledger/ledger.dart';\n",
          '$_app/src/app/x.dart': "import 'package:vault/ledger_vault.dart';\n",
        }),
        isEmpty,
      );
    });
  });

  group('A4-pure-calc', () {
    const rule = PureCalc();
    test('flags impure imports and hidden inputs', () {
      final v = run(rule, {
        'packages/core/lib/src/a.dart':
            "import 'package:flutter/foundation.dart';\n"
            "import 'dart:io';\n"
            'final a = DateTime.now();\n'
            'final b = Stopwatch();\n'
            'final c = Random(3);\n'
            'final d = new DateTime.now();\n',
        'packages/domain/lib/src/b.dart': "import 'dart:ui';\n",
      });
      expect(v, hasLength(7));
    });
    test('covers the lib of every ledger subject package', () {
      final v = run(rule, {
        'packages/ledger/loans/lib/calc/plan.dart':
            "import 'dart:io';\nfinal a = DateTime.now();\n",
        'packages/ledger/trade_costs/lib/model/x.dart':
            "import 'package:flutter/widgets.dart';\n",
        'packages/ledger/loans/test/calc/plan_test.dart':
            'final a = DateTime.now();\n',
      });
      expect(v.map((e) => e.file), [
        'packages/ledger/loans/lib/calc/plan.dart',
        'packages/ledger/loans/lib/calc/plan.dart',
        'packages/ledger/trade_costs/lib/model/x.dart',
      ]);
    });
    test("covers a module's calc and model, not its feature", () {
      final v = run(rule, {
        'modules/loans/lib/src/calc/plan.dart': "import 'dart:io';\n",
        'modules/loans/lib/src/model/rate.dart': 'final a = DateTime.now();\n',
        'modules/loans/lib/src/feature/page.dart':
            "import 'package:flutter/widgets.dart';\n",
        'modules/loans/test/calc/plan_test.dart': 'final a = DateTime.now();\n',
      });
      expect(v.map((e) => e.file), [
        'modules/loans/lib/src/calc/plan.dart',
        'modules/loans/lib/src/model/rate.dart',
      ]);
    });
    test('passes pure code, the clock file and tests', () {
      expect(
        run(rule, {
          'packages/core/lib/src/a.dart':
              "import 'dart:math';\nint f(DateTime d) => d.year;\n",
          'packages/core/lib/time/clock.dart': 'final a = DateTime.now();\n',
          'packages/core/test/a_test.dart': 'final a = DateTime.now();\n',
        }),
        isEmpty,
      );
    });
  });

  group('B2-number-format', () {
    const rule = NumberFormat();
    test('flags formatting and parsing by hand', () {
      final v = run(rule, {
        '$_app/src/features/a/x.dart': '''
void f(double d, String s) {
  d.toStringAsFixed(2);
  d.toStringAsPrecision(3);
  int.parse(s);
  int.tryParse(s);
  double.parse(s);
  double.tryParse(s);
  num.parse(s);
  num.tryParse(s);
}
''',
      });
      expect(v, hasLength(8));
    });
    test("looks at the design system and a module's feature too", () {
      final v = run(rule, {
        'packages/design/lib/a.dart': 'void f(String s) { int.parse(s); }\n',
        'modules/loans/lib/src/feature/b.dart':
            'void f(String s) { int.parse(s); }\n',
        // A module's calculation and tests are not screens.
        'modules/loans/lib/src/calc/c.dart':
            'void f(String s) { int.parse(s); }\n',
        'modules/loans/test/d_test.dart':
            'void f(String s) { int.parse(s); }\n',
      });
      expect(v.map((e) => e.file), [
        'modules/loans/lib/src/feature/b.dart',
        'packages/design/lib/a.dart',
      ]);
    });
    test('the old formatting folder is no longer an owner', () {
      expect(
        run(rule, {
          '$_app/src/core/formatting/a.dart':
              'void f(String s) { int.parse(s); }\n',
        }),
        hasLength(1),
      );
    });
    test('passes the owners and other parse calls', () {
      expect(
        run(rule, {
          'packages/design/lib/display/a.dart':
              'void f(String s) { int.parse(s); }\n',
          '$_app/src/features/a/x.dart':
              'void f(String s) { DateTime.parse(s); s.trim(); }\n',
          'packages/core/lib/src/a.dart':
              'void f(String s) { int.parse(s); }\n',
        }),
        isEmpty,
      );
    });
  });

  group('B4-calendar-by-hand', () {
    const rule = CalendarByHand();
    test('flags a day strip, a month end, a month step and a month count', () {
      final v = run(rule, {
        '$_feat/a/x.dart': '''
void f(DateTime d, DateTime t, int year, int month) {
  final a = DateTime.utc(d.year, d.month, d.day);
  final b = DateTime.utc(year, month + 1, 0);
  final c = DateTime.utc(d.year, d.month - 1);
  final e = d.year * 12 + d.month;
}
''',
        'packages/domain/lib/src/y.dart':
            'final a = DateTime.utc(t.year, t.month, t.day);\n',
      });
      expect(v.map((e) => e.message), [
        'a day stripped by hand: use dayOf',
        'a month end by hand: use monthEnd or daysInMonth',
        'a month stepped by hand: use monthStart or shiftMonth',
        'months counted by hand: use monthIndex',
        'a day stripped by hand: use dayOf',
      ]);
    });
    test('passes core\'s time folder, tests, other days and other '
        'products', () {
      expect(
        run(rule, {
          'packages/core/lib/time/utc_days.dart':
              'final a = DateTime.utc(d.year, d.month, d.day);\n',
          'apps/expense_tracker/test/x_test.dart':
              'final a = DateTime.utc(d.year, d.month, d.day);\n',
          '$_feat/a/x.dart': '''
void f(DateTime d, DateTime e, int year) {
  final a = DateTime.utc(d.year, e.month, d.day);
  final b = DateTime.utc(year, 3, 1);
  final c = DateTime.utc(year, 1);
  final g = 12 * 7;
}
''',
        }),
        isEmpty,
      );
    });
  });

  group('B4-calendar-by-hand: a step that keeps its day', () {
    const rule = CalendarByHand();
    test('flags a month or year step with a day, in the app, the packages '
        'and infrastructure', () {
      final v = run(rule, {
        '$_feat/a/x.dart': '''
void f(DateTime end, DateTime today) {
  final a = DateTime.utc(end.year, end.month + 1, end.day);
  final b = DateTime.utc(today.year, today.month - 3, today.day);
  final c = DateTime.utc(today.year - 1, today.month, today.day);
  final d = DateTime.utc(today.year, today.month - 1, 15);
}
''',
        'infrastructure/market/lib/src/x.dart': '''
void f(DateTime today, int back) {
  final m = DateTime.utc(today.year, today.month - back);
  final e = DateTime.utc(today.year + 1, today.month, today.day);
}
''',
      });
      const step =
          'a month or year stepped by hand with its day: use monthsAfter '
          'or yearBefore';
      expect(
        [for (final e in v) (e.file, e.line, e.message)],
        [
          ('$_feat/a/x.dart', 2, step),
          ('$_feat/a/x.dart', 3, step),
          ('$_feat/a/x.dart', 4, step),
          ('$_feat/a/x.dart', 5, step),
          (
            'infrastructure/market/lib/src/x.dart',
            2,
            'a month stepped by hand: use monthStart or shiftMonth',
          ),
          ('infrastructure/market/lib/src/x.dart', 3, step),
        ],
      );
    });
    test('passes day 1, a year brought to another calendar, a day step and '
        'infrastructure tests', () {
      expect(
        run(rule, {
          '$_feat/a/x.dart': '''
void f(DateTime d, int rocYear, int month, int day, int i) {
  final a = DateTime.utc(d.year, d.month + i, 1);
  final b = DateTime.utc(rocYear + rocYearOffset, month, day);
  final c = DateTime.utc(d.year, d.month, d.day + 1);
}
''',
          'infrastructure/market/test/x_test.dart':
              'final a = DateTime.utc(d.year, d.month - 1, d.day);\n',
        }),
        isEmpty,
      );
    });
  });

  group('B4-calendar-by-hand: steps written another way', () {
    const rule = CalendarByHand();
    const step =
        'a month or year stepped by hand with its day: use monthsAfter '
        'or yearBefore';
    test('flags a step in brackets, with hours, local, a year stepped by a '
        'value, and a step in a ?:', () {
      final v = run(rule, {
        '$_feat/a/x.dart': '''
void f(DateTime d, int y, int m, int n) {
  final a = DateTime.utc(y, (m - 1), d.day);
  final b = DateTime.utc(y, m - 1, d.day, 0);
  final c = DateTime(y, m - 1, d.day);
  final e = DateTime.utc(d.year - n, d.month, d.day);
  final g = DateTime.utc(m == 1 ? y - 1 : y, m == 1 ? 12 : m - 1, d.day);
  final h = DateTime(y, m + 1, 0);
  final i = DateTime.utc(y, (m + 1), (0));
  final j = DateTime(y, m == 12 ? 1 : m + 1);
}
''',
      });
      expect(
        [for (final e in v) (e.line, e.message)],
        [
          (2, step),
          (3, step),
          (4, step),
          (5, step),
          (6, step),
          (7, 'a month end by hand: use monthEnd or daysInMonth'),
          (8, 'a month end by hand: use monthEnd or daysInMonth'),
          (9, 'a month stepped by hand: use monthStart or shiftMonth'),
        ],
      );
    });
    test('passes day 1 in brackets, an offset year, a local day of a moment '
        'and a ?: without a step', () {
      expect(
        run(rule, {
          '$_feat/a/x.dart': '''
void f(DateTime d, int y, int m, int rocYear, bool b) {
  final a = DateTime(y, m - 1, (1));
  final c = DateTime.utc(rocYear + rocYearOffset, m, d.day, 12);
  final e = DateTime(d.year, d.month, d.day);
  final g = DateTime.utc(b ? y : d.year, b ? m : d.month, d.day);
}
''',
        }),
        isEmpty,
      );
    });
  });

  group('B4-calendar-by-hand: a BusinessDate by hand', () {
    const rule = CalendarByHand();
    test('flags a month stepped on any day, a month start of a date\'s own '
        'month, a month end and a year step with its day', () {
      final v = run(rule, {
        '$_app/src/core/x.dart': '''
void f(BusinessDate day, DateTime t, int y, int m) {
  final a = BusinessDate(day.year, day.month + 1, 1);
  final b = day.month == 12
      ? BusinessDate(day.year + 1, 1, 1)
      : BusinessDate(day.year, day.month + 1, 1);
  final c = BusinessDate(day.year, day.month, 1);
  final e = BusinessDate(t.year, t.month, 1);
  final g = BusinessDate(y, m, 0);
  final h = BusinessDate(day.year - 1, day.month, day.day);
}
''',
      });
      expect(
        [for (final e in v) (e.line, e.message)],
        [
          (2, 'a month stepped by hand: use BusinessDate.nextMonthStart'),
          (5, 'a month stepped by hand: use BusinessDate.nextMonthStart'),
          (6, 'a month start by hand: use BusinessDate.monthStart'),
          (7, 'a month start by hand: use BusinessDate.monthStart'),
          (8, 'a month end by hand: use monthEnd or daysInMonth'),
          (
            9,
            'a month or year stepped by hand with its day: use monthsAfter '
                'or yearBefore',
          ),
        ],
      );
    });
    test('passes a date written out, a day copied, another month\'s first '
        'day, a year step to 1 January, core\'s time folder and tests', () {
      expect(
        run(rule, {
          '$_app/src/core/x.dart': '''
void f(BusinessDate d, DateTime t, int y, int m) {
  final a = BusinessDate(2016, 1, 1);
  final b = BusinessDate(t.year, t.month, t.day);
  final c = BusinessDate(y, m, 1);
  final e = BusinessDate(d.year + 1, 1, 1);
  final g = BusinessDate.of(t).monthStart;
}
''',
          'packages/core/lib/time/calendar_day.dart':
              'final a = BusinessDate(year, month + 1, 1);\n',
          'apps/expense_tracker/test/x_test.dart':
              'final a = BusinessDate(d.year, d.month + 1, 1);\n',
        }),
        isEmpty,
      );
    });
  });

  group('B4-calendar-by-hand: a local midnight compared', () {
    const rule = CalendarByHand();
    const message =
        'a local midnight compared as a moment with the ledger\'s UTC days: '
        'compare dayOf of both';
    test('flags a local midnight compared written there or through a local '
        'variable, on either side', () {
      final v = run(rule, {
        '$_feat/a/x.dart': '''
bool f(DateTime d, DateTime from, DateTime to, int y, int m) {
  final day = DateTime(d.year, d.month, d.day);
  final a = !day.isBefore(from) && !day.isAfter(to);
  final b = from.isAfter(DateTime(y, m));
  final c = (DateTime(y, m, 1)).compareTo(to);
  return a && b && to.isAtSameMomentAs(day);
}
''',
      });
      expect(
        [for (final e in v) (e.line, e.message)],
        [(3, message), (3, message), (4, message), (5, message), (6, message)],
      );
    });
    test('passes UTC midnights, a local moment with hours, a local midnight '
        'not compared, and dayOf', () {
      expect(
        run(rule, {
          '$_feat/a/x.dart': '''
bool f(DateTime d, DateTime from, int y, int m) {
  final day = DateTime.utc(y, m, 1);
  final noon = DateTime(y, m, 1, 12);
  final shown = DateTime(y, m);
  final a = day.isBefore(from) || noon.isAfter(from);
  final b = dayOf(d).isAfter(dayOf(from));
  return a && b && shown.year == y;
}
''',
        }),
        isEmpty,
      );
    });
    test('passes a name held in one function and a parameter, loop '
        'variable or later value of that name elsewhere', () {
      expect(
        run(rule, {
          '$_feat/a/x.dart': '''
DateTime f(int y, int m, int d) {
  final day = DateTime(y, m, d);
  return day;
}
bool g(DateTime day, DateTime other) => day.isAfter(other);
bool h(DateTime other, List<DateTime> days) {
  {
    final start = DateTime(other.year, other.month);
    print(start);
  }
  var today = DateTime(2026, 1, 1);
  today = DateTime.utc(2026, 1, 1);
  for (final day in days) {
    if (day.isBefore(other)) return true;
  }
  final check = (DateTime start) => start.isAfter(other);
  return check(other) && today.isAfter(other);
}
''',
        }),
        isEmpty,
      );
    });
    test('still flags a name held in the same function, in a closure '
        'within it, or assigned a local midnight later', () {
      final v = run(rule, {
        '$_feat/a/x.dart': '''
bool f(DateTime other, int y, int m) {
  final day = DateTime(y, m, 1);
  var end = DateTime.utc(y, m, 1);
  end = DateTime(y, m, 2);
  bool later() => day.isAfter(other);
  return later() && end.isBefore(other);
}
''',
      });
      expect(
        [for (final e in v) (e.line, e.message)],
        [(5, message), (6, message)],
      );
    });
  });

  group('B5-owned-values', () {
    const rule = OwnedValues();
    test('flags an owned value outside its owner', () {
      final v = run(rule, {
        'packages/design/lib/paint.dart':
            "const f = TextStyle(fontFamily: 'Nunito');\n",
        '$_app/src/app/about.dart':
            "const b = String.fromEnvironment('APP_BUILD');\n",
        'packages/domain/lib/src/c.dart': 'bool f(int y) => y > 9999;\n',
        'packages/design/lib/display/d.dart': "const home = 'TWD';\n",
      });
      expect(v, hasLength(4));
      expect(v.map((e) => e.message), [
        contains('app_update.dart'),
        contains('money.dart'),
        contains('theme.dart'),
        contains('month_arithmetic.dart'),
      ]);
    });
    test("the repository's address has one owner", () {
      const repo = 'https://github.com/swz0103/ExpenseTracker-V2';
      final v = run(rule, {
        '$_feat/settings/model/app_update.dart': "const r = '$repo';\n",
        '$_app/src/core/messages/legal_messages.dart': "const r = '$repo';\n",
        // Built on the owner's constant: not the value written again.
        '$_feat/b/x.dart': "const r = '\${LicenseWords.repository}/x';\n",
      });
      expect(v, hasLength(1));
      expect(v.single.file, endsWith('app_update.dart'));
      expect(v.single.message, contains('legal_messages.dart'));
    });
    test('passes the owners, tests and other values', () {
      expect(
        run(rule, {
          'packages/design/lib/theme.dart':
              "const f = TextStyle(fontFamily: 'Nunito');\n",
          '$_app/src/features/settings/model/app_update.dart':
              "const b = int.fromEnvironment('APP_BUILD');\n",
          'packages/core/lib/time/month_arithmetic.dart':
              'const maxYear = 9999;\n',
          'packages/core/lib/money/money.dart': "const ntd = 'TWD';\n",
          'packages/core/test/time/x_test.dart': 'final y = 9999;\n',
          '$_feat/a/x.dart': "const n = 'Nunito Sans'; const m = 999;\n",
        }),
        isEmpty,
      );
    });
  });

  group('B3-clock', () {
    const rule = ClockAndPadding();
    test('flags DateTime.now() and padLeft(2, 0)', () {
      final v = run(rule, {
        '$_app/src/features/a/x.dart': '''
void f(int m) {
  final a = DateTime.now();
  final b = m.toString().padLeft(2, '0');
}
''',
      });
      expect(v, hasLength(2));
      expect(v.map((e) => e.message), [
        'DateTime.now() outside the clock',
        contains('padLeft'),
      ]);
    });
    test('flags the clock read through an import prefix or torn off', () {
      final v = run(rule, {
        '$_app/src/features/a/x.dart': '''
import 'dart:core' as core;
final a = core.DateTime.now();
final b = core.DateTime.now;
final c = [1].map((_) => DateTime.now);
final d = new core.DateTime.now();
final e = clock.now();
''',
      });
      expect(v.map((e) => e.line), [2, 3, 4, 5]);
    });
    test('passes the owners and other paddings', () {
      expect(
        run(rule, {
          '$_app/src/core/time/app_clock.dart': 'final a = DateTime.now();\n',
          '$_app/main.dart': 'final a = DateTime.now();\n',
          '$_app/main_preview.dart': 'final a = DateTime.now();\n',
          'packages/design/lib/display/d.dart':
              "String f(int m) => m.toString().padLeft(2, '0');\n",
          '$_app/src/features/a/x.dart':
              "String f(int m) => m.toString().padLeft(3, '0');\n",
        }),
        isEmpty,
      );
    });
  });

  group('B7-status-words', () {
    const rule = StatusWordLiterals();
    test("a module's statuses are worded in its words file only", () {
      final v = run(rule, {
        'modules/loans/lib/src/feature/look.dart': "const a = '已結清';\n",
        'modules/loans/lib/src/model/words.dart': "const a = '已結清';\n",
      });
      expect(v.map((e) => e.file), ['modules/loans/lib/src/feature/look.dart']);
    });
    test('flags a status word in a plain, interpolated or nested literal', () {
      final v = run(rule, {
        '$_app/src/features/a/x.dart': r'''
const a = '已逾期';
String b(int n) => '超支 $n';
String c(bool x) => '${x ? '已入帳' : 'plain'} items';
const d = '剩下';
''',
      });
      // a, b, and the nested '已入帳' inside c; d holds no status word.
      expect(v, hasLength(3));
      expect(v.map((x) => x.line), [1, 2, 3]);
    });
    test('leaves the presentation, its messages and comments alone', () {
      expect(
        run(rule, {
          '$_app/design_system/display/status.dart': "const a = '已逾期';\n",
          'packages/design/lib/words/status_words.dart': "const a = '已賣光';\n",
          '$_app/src/features/a/x.dart': '// 已逾期 in a comment\nconst a = 1;\n',
          'packages/domain/lib/x.dart': "const a = '超支';\n",
        }),
        isEmpty,
      );
    });
  });

  group('B9-text-literals', () {
    const rule = TextLiterals();
    test("a module's lib writes its words only in its words file", () {
      final v = run(rule, {
        'modules/loans/lib/src/feature/page.dart': "const a = '代墊';\n",
        'modules/loans/lib/src/model/words.dart': "const a = '代墊';\n",
        'modules/loans/test/page_test.dart': "const a = '代墊';\n",
        'packages/design/lib/words/words.dart': "const a = '收入';\n",
      });
      expect(v.map((e) => e.file), ['modules/loans/lib/src/feature/page.dart']);
    });
    test('counts simple, interpolated and adjacent literals once each', () {
      final v = run(rule, {
        '$_app/src/features/a/x.dart': r'''
const a = '新增';
String b(int n) => '共 $n 筆';
const c = '第一行'
    '第二行';
const d = 'plain';
String e(int n) => '${n > 1 ? '多' : 'plain'} items';
''',
      });
      // a, b, c (once), and the nested '多' inside e's interpolation.
      expect(v, hasLength(4));
    });
    test('leaves out assert, Error throws, the owner and other places', () {
      expect(
        run(rule, {
          '$_app/src/features/a/x.dart': '''
void f(int n) {
  assert(n > 0, '必須大於零');
  if (n < 0) throw StateError('不可能');
  if (n < 0) throw ArgumentError('壞了');
}
''',
          '$_app/src/core/messages/m.dart': "const a = '訊息';\n",
          'packages/design/lib/x.dart': "const a = '訊息';\n",
          '$_app/src/app/y.dart': "const a = 'english';\n",
        }),
        isEmpty,
      );
    });
    test('still counts a thrown non-Error and the shell', () {
      final v = run(rule, {
        '$_app/src/app/y.dart': "void f() { throw FormatException('壞了'); }\n",
      });
      expect(v, hasLength(1));
    });
  });

  group('D2-no-part', () {
    const rule = NoPart();
    test('counts part and part of', () {
      final v = run(rule, {
        '$_app/src/a.dart': "part 'b.dart';\npart 'c.dart';\n",
        '$_app/src/b.dart': "part of 'a.dart';\n",
      });
      expect(v, hasLength(3));
    });
    test('passes a plain library', () {
      expect(run(rule, {'$_app/src/a.dart': "import 'b.dart';\n"}), isEmpty);
    });
  });

  group('D4-function-branches', () {
    const rule = FunctionBranches();
    String ifs(int count) => '  if (a) f();\n' * count;
    test('counts a function or method that goes too many ways', () {
      final v = run(rule, {
        '$_app/src/a.dart':
            'void top(bool a) {\n${ifs(30)}}\n'
            'class A {\n'
            '  /// Doc.\n'
            '  void m(bool a, bool b, int? c) {\n${ifs(20)}'
            '  while (a && b || a) { for (;;) {} }\n'
            '  do { a ? f() : g(c ?? 1); } while (b);\n'
            '  try { f(); } catch (e) { rethrow; }\n'
            '  final l = [if (a) 1, for (;;) if (b) 2];\n'
            '  }\n'
            '}\n',
      });
      expect(v.map((e) => e.message), [
        startsWith('top may go 31 ways'),
        // 1 + 20 + (while, &&, ||, for) + (do, ?:, ??) + catch + 3.
        startsWith('m may go 32 ways'),
      ]);
      expect(v[1].line, 35);
    });
    test('passes the guide itself, a table of cases and tests', () {
      final cases = [for (var i = 0; i < 90; i++) '    $i => $i,\n'].join();
      expect(
        run(rule, {
          '$_app/src/a.dart':
              'void top(bool a) {\n${ifs(29)}}\n'
              'int table(int i) => switch (i) {\n$cases    _ => 0,\n  };\n',
          'packages/x/test/a_test.dart': 'void top(bool a) {\n${ifs(60)}}\n',
        }),
        isEmpty,
      );
    });
  });

  group('D3-function-length', () {
    const rule = FunctionLength();
    String body(int lines) => List.filled(lines - 2, '  f();').join('\n');
    test('counts a function, method or constructor over the guide', () {
      final v = run(rule, {
        '$_app/src/a.dart':
            'void top() {\n${body(81)}\n}\n'
            'class A {\n'
            '  /// Doc.\n'
            '  @override\n'
            '  void m() {\n${body(81)}\n  }\n'
            '  A() {\n${body(81)}\n  }\n'
            '}\n',
        'modules/x/lib/src/calc/b.dart': 'int g() {\n${body(90)}\n}\n',
      });
      expect(v.map((e) => e.message), [
        startsWith('top is 81 lines'),
        startsWith('m is 81 lines'),
        startsWith('the constructor is 81 lines'),
        startsWith('g is 90 lines'),
      ]);
      // The signature's line, below the doc comment and annotations.
      expect(v[1].line, 85);
    });
    test('passes the guide itself, excused ones and tests', () {
      expect(
        run(rule, {
          '$_app/src/a.dart':
              'void top() {\n${body(80)}\n}\n'
              '// Exception to function length: a table.\n'
              'void table() {\n${body(200)}\n}\n'
              'class A {\n'
              '  /// Doc.\n'
              '  // Exception to function length: one case per glyph,\n'
              '  // drawn by the tool.\n'
              '  @override\n'
              '  void m() {\n${body(120)}\n  }\n'
              '}\n',
          'apps/expense_tracker/test/a_test.dart':
              'void main() {\n${body(300)}\n}\n',
        }),
        isEmpty,
      );
    });
    test('the excuse needs a reason after it', () {
      final v = run(rule, {
        '$_app/src/a.dart':
            '// Exception to function length\n'
            'void bare() {\n${body(90)}\n}\n'
            '// Exception to function length:\n'
            'void empty() {\n${body(90)}\n}\n',
      });
      expect(v.map((e) => e.message), [
        startsWith('bare is'),
        startsWith('empty is'),
      ]);
    });
    test('counts a local function inside the one holding it', () {
      final v = run(rule, {
        '$_app/src/a.dart':
            'void outer() {\n  void inner() {\n${body(50)}\n  }\n'
            '${body(40)}\n}\n',
      });
      expect(v.single.message, startsWith('outer is'));
    });
  });

  group('E1-catch-handled', () {
    const rule = CatchHandled();
    test('flags a swallowed error, one per catch clause', () {
      final v = run(rule, {
        '$_app/src/a.dart': '''
void f() {
  try { g(); } catch (e) { print(e); }
  try { g(); } on Object { }
  try { g(); } catch (e) { h(); } catch (_) {}
}
''',
      });
      expect(v, hasLength(4));
    });
    test('a throw or record inside a closure made in the catch does not '
        'handle it', () {
      final v = run(rule, {
        '$_app/src/a.dart': '''
void f() {
  try { g(); } catch (e) { later(() => throw StateError('x')); }
  try { g(); } catch (e) { later(() { log.record('x', e); }); }
}
''',
      });
      expect(v, hasLength(2));
    });
    test('passes rethrow, throw, ErrorLog and record/report', () {
      expect(
        run(rule, {
          '$_app/src/a.dart': '''
void f() {
  try { g(); } catch (e) { rethrow; }
  try { g(); } catch (e) { throw StateError('x'); }
  try { g(); } catch (e) { ErrorLog.instance.record('x', e); }
  try { g(); } catch (e) { logger.record('x', e); }
  try { g(); } catch (e) { service.report(e); }
  try { g(); } catch (e, s) { completer.completeError(e, s); }
}
''',
        }),
        isEmpty,
      );
    });
  });

  group('E2-error-records', () {
    const rule = ErrorRecords();
    test('flags an inline label and a catch whose stack is not recorded', () {
      final v = run(rule, {
        '$_app/src/a.dart': '''
void f() {
  try { g(); } catch (e, s) { ErrorLog.instance.record('步驟', e, s); }
  try { g(); } catch (e) { ErrorLog.instance.record(Steps.a, e); }
  try { g(); } catch (e, s) { log.record(Steps.a, e); }
  try { g(); } catch (e, s) { widget.looks.record(Steps.a, Fault(e)); }
  try { g(); } catch (e, s) {
    try { h(); } catch (f) { ErrorLog.instance.record(Steps.a, f, s); }
  }
  ErrorLog.instance.record('步驟', StateError('x'));
}
''',
        '$_app/src/b.dart': '''
void f() {
  try { g(); } catch (e) { ErrorLog.instance.record('步驟', e); }
}
''',
      });
      expect(
        [for (final x in v) '${x.file.split('/').last}:${x.line}'],
        [
          'a.dart:2',
          'a.dart:3',
          'a.dart:4',
          'a.dart:5',
          'a.dart:7',
          'a.dart:9',
          'b.dart:2',
          'b.dart:2',
        ],
      );
    });
    test('passes named labels with their stacks, and other records', () {
      expect(
        run(rule, {
          '$_app/src/a.dart': '''
void f() {
  try { g(); } catch (e, s) { ErrorLog.instance.record(Steps.a, e, s); }
  try { g(); } on Object catch (error, stack) {
    looks.record(exportStep, Fault(error), stack);
  }
  try { g(); } catch (e, s) { aside.record('shelf', e); }
  ErrorLog.instance.record(Steps.a, StateError('x'));
  f.catchError((Object e, StackTrace s) => log.record(Steps.a, e, s));
}
''',
        }),
        isEmpty,
      );
    });
  });

  group('C1-tests-exist', () {
    const rule = TestsExist();
    test('flags a core file and a feature without tests', () {
      final v = run(rule, {
        'packages/core/lib/src/a/money.dart': '',
        'packages/core/lib/src/a/fx.dart': '',
        'packages/core/test/a/money_test.dart': '',
        '$_feat/accounts/ui/page.dart': '',
        '$_feat/tags/ui/page.dart': '',
        'apps/expense_tracker/test/features/tags/ui/page_test.dart': '',
      });
      expect(v.map((e) => e.file), [
        'packages/core/lib/src/a/fx.dart',
        '$_feat/accounts',
      ]);
    });
    test('every lib file of a ledger package needs a test', () {
      final v = run(rule, {
        'packages/ledger/loans/lib/calc/loan_plan.dart': '',
        'packages/ledger/loans/lib/model/rate.dart': '',
        'packages/ledger/loans/test/calc/loan_plan_test.dart': '',
        'packages/ledger/trade_costs/lib/calc/settlement.dart': '',
        // A test of the same name in another package does not count.
        'packages/ledger/loans/test/settlement_test.dart': '',
      });
      expect(v.map((e) => e.file), [
        'packages/ledger/loans/lib/model/rate.dart',
        'packages/ledger/trade_costs/lib/calc/settlement.dart',
      ]);
    });
    test('every lib file of a module needs a test, its feature too, '
        'not its entry files', () {
      final v = run(rule, {
        'modules/loans/lib/src/calc/loan_plan.dart': '',
        'modules/loans/lib/src/feature/loans_module.dart': '',
        'modules/loans/test/calc/loan_plan_test.dart': '',
        // Entry files only export.
        'modules/loans/lib/ledger_loans.dart': '',
        'modules/loans/lib/feature.dart': '',
        'modules/README.md': '',
      });
      expect(v.map((e) => e.file), [
        'modules/loans/lib/src/feature/loans_module.dart',
      ]);
    });
    test('passes when every file and feature is covered', () {
      expect(
        run(rule, {
          'packages/domain/lib/src/a/b.dart': '',
          'packages/domain/test/b_test.dart': '',
          'packages/domain/lib/a.dart': '',
          '$_feat/tags/ui/page.dart': '',
          'apps/expense_tracker/test/features/tags/page_test.dart': '',
        }),
        isEmpty,
      );
    });
  });
}
