import 'dart:convert';
import 'dart:io';

import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/record_fields.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/record_json.dart'
    show storedBudgetWarning;
import 'package:expense_tracker/src/core/ledger/persistence/record_version.dart';
import 'package:expense_tracker/src/core/ledger/persistence/restore_check.dart'
    show knownShelves;
import 'package:expense_tracker/src/features/entries/model/compose_form.dart'
    show ComposeMode;
import 'package:flutter_test/flutter_test.dart';
import 'package:vault/backup_security.dart';
import 'package:vault/ledger_vault.dart';

import '../support/records_doc.dart';

/// docs/architecture/records.md says what every kind of record holds, for
/// who reads a backup without the app: held to the fields the program
/// reads and to the books each version wrote. The types of every field
/// are held by record_fields_test, on records with each of them set.
void main() {
  final doc = RecordsDoc.read();

  test('the page has every kind of record, and every field read of it', () {
    expect(doc.fields.keys.toSet(), knownShelves);
    for (final MapEntry(key: kind, value: read) in recordFields.entries) {
      expect(doc.fields[kind]!.keys.toSet(), {
        ...read,
        // The count of time a trashed entry carries, and the two other
        // rows of the book's settings: read apart from [recordFields].
        if (kind == 'trash') ...['clock', 'at'],
        if (kind == 'setting') ...['names', 'fixes'],
      }, reason: kind);
    }
  });

  test('the page names every value a field can have', () {
    for (final (kind, values) in <(String, List<Enum>)>[
      ('account', AccountKind.values),
      ('account', LoanRepay.values),
      ('account', LoanPrepay.values),
      ('entry', EntryType.values),
      ('entry', EntryMark.values),
      ('recurring', RepeatUnit.values),
      ('capture', CaptureState.values),
      ('draft', ComposeMode.values),
    ]) {
      for (final value in values) {
        expect(doc.sections[kind], contains('`${value.name}`'), reason: kind);
      }
    }
    final page = File('../../docs/architecture/records.md').readAsStringSync();
    expect(page, contains('現在是 $recordVersion，'));
    expect(doc.sections['budget'], contains('沒有就是 $storedBudgetWarning'));
  });

  for (final dir
      in Directory('test/fixtures/books')
          .listSync()
          .whereType<Directory>()
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path))) {
    final version = dir.uri.pathSegments.lastWhere((s) => s.isNotEmpty);
    test('the book $version wrote is as the page says', () async {
      final copy = Directory.systemTemp.createTempSync('records-doc-');
      addTearDown(() => copy.deleteSync(recursive: true));
      for (final f in Directory('${dir.path}/vault').listSync()) {
        if (f is File) f.copySync('${copy.path}/${f.uri.pathSegments.last}');
      }
      final open = await LedgerVault(
        copy,
        codec: KeyringCodec(minimumPassword: 6),
      ).unlockWithPassword('fixture password');
      addTearDown(open.close);
      // As that version wrote them: nothing brought up yet.
      final rows = open.store.rows();
      expect(rows, isNotEmpty);
      for (final row in rows) {
        final fields = doc.fields[row.shelf];
        expect(fields, isNotNull, reason: row.shelf);
        // A receipt's row is its photo's name.
        if (row.shelf == 'receipt') continue;
        final json = jsonDecode(row.body) as Map<String, Object?>;
        expect(doc.problems(row.shelf, json), isEmpty);
        for (final MapEntry(key: name, value: field) in fields!.entries) {
          if (field.always) {
            expect(json, contains(name), reason: '${row.shelf} ${row.id}');
          }
          if (json.containsKey(name) && field.since != null) {
            expect(
              _older(version, field.since!),
              isFalse,
              reason: '${row.shelf}.$name is in the book of $version',
            );
          }
        }
      }
    });
  }
}

/// Whether version [a] came before [b].
bool _older(String a, String b) {
  final [mine, other] = [
    for (final v in [a, b]) [for (final part in v.split('.')) int.parse(part)],
  ];
  for (final (i, n) in mine.indexed) {
    if (n != other[i]) return n < other[i];
  }
  return false;
}
