import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// The business rules run anywhere: no files, network, database or UI.
/// The folders of their code: a package's `lib`, and of a module only
/// its calculation and model (its `lib/src/feature` adds pages).
const platformFree = [
  'packages/core/lib',
  'packages/domain/lib',
  'packages/kernel/lib',
  'packages/ledger/entries/lib',
  'packages/ledger/accounts/lib',
  'modules/loans/lib/src/calc',
  'modules/loans/lib/src/model',
  'modules/reports/lib/src/calc',
  'modules/reports/lib/src/model',
  'modules/budgets/lib/src/calc',
  'modules/budgets/lib/src/model',
  'modules/goals/lib/src/calc',
  'modules/goals/lib/src/model',
  'modules/recap/lib/src/calc',
  'modules/recap/lib/src/model',
  'modules/lottery/lib/src/calc',
  'modules/rates/lib/src/calc',
  'modules/captures/lib/src/calc',
  'modules/import_export/lib/src/calc',
  'modules/import_export/lib/src/model',
  'modules/recurring/lib/src/calc',
  'modules/recurring/lib/src/model',
  'modules/cards/lib/src/calc',
  'modules/cards/lib/src/model',
  'modules/investments/lib/src/calc',
  'modules/investments/lib/src/model',
  'packages/ledger/trade_costs/lib',
];

/// The only SDK libraries the business packages may use.
const allowedSdk = {
  'dart:async',
  'dart:collection',
  'dart:convert',
  'dart:core',
  'dart:math',
  'dart:typed_data',
};

/// Packages the business rules must never reach for.
const forbiddenPackages = {'flutter', 'storage', 'vault', 'market', 'sqlite3'};

final _directive = RegExp(r'''^\s*(?:import|export)\s+['"]([^'"]+)['"]''');

void main() {
  test('the business packages import no platform library', () {
    final root = p.normalize(p.join(Directory.current.path, '..', '..'));
    final offenders = <String>[];
    var checked = 0;
    for (final package in platformFree) {
      final lib = Directory(p.join(root, package));
      for (final file in lib.listSync(recursive: true).whereType<File>()) {
        if (!file.path.endsWith('.dart')) continue;
        checked++;
        final lines = file.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          final uri = _directive.firstMatch(lines[i])?.group(1);
          if (uri == null) continue;
          final where = '${p.relative(file.path, from: root)}:${i + 1} $uri';
          if (uri.startsWith('dart:') && !allowedSdk.contains(uri)) {
            offenders.add(where);
          }
          if (uri.startsWith('package:')) {
            final name = uri.substring('package:'.length).split('/').first;
            if (forbiddenPackages.contains(name)) offenders.add(where);
          }
        }
      }
    }
    expect(checked, greaterThan(10));
    expect(offenders, isEmpty);
  });
}
