import 'dart:io';

import 'package:expense_tracker/src/core/platform/app_files.dart';
import 'package:flutter_test/flutter_test.dart';

/// Android's own backup takes one thing of the app: the encrypted copy of
/// the ledger in files/cloud/ (LedgerFolder.cloudCopy), to the person's Google
/// account and to a new phone. Not the ledger itself, its key or the
/// settings: brought back, the welcome offers the copy and replaces
/// nothing unasked. Android 11 and earlier read backup_rules.xml,
/// Android 12 and later data_extraction_rules.xml.
void main() {
  const android = 'android/app/src/main';
  const onlyTheCopy = {'file:cloud/'};

  String read(String name) => File('$android/res/xml/$name').readAsStringSync();

  /// The `<include domain=… path=…>` of [part] as `domain:path`, its
  /// attributes in either order; [part] excludes nothing, so what is not
  /// included stays on the phone. An include read no other way fails
  /// here rather than going unseen.
  Set<String> included(String part) {
    expect(part.contains('<exclude'), isFalse, reason: 'excludes');
    final tags = RegExp(r'<include\b[^>]*>').allMatches(part).toList();
    final found = <String>{};
    for (final tag in tags) {
      String? attribute(String name) =>
          RegExp('\\b$name="([^"]*)"').firstMatch(tag[0]!)?[1];
      final domain = attribute('domain');
      final path = attribute('path');
      expect(domain != null && path != null, isTrue, reason: tag[0]);
      found.add('$domain:$path');
    }
    return found;
  }

  test('the reader of the rules sees every include, however written', () {
    expect(included('<include domain="file" path="cloud/"/>'), {'file:cloud/'});
    expect(
      included(
        '<include path="cloud/" domain="file" />\n'
        '<include\n  domain="sharedpref"\n  path="."\n/>',
      ),
      {'file:cloud/', 'sharedpref:.'},
    );
    expect(included('<full-backup-content></full-backup-content>'), isEmpty);
  });

  String section(String text, String name) {
    final start = text.indexOf('<$name>');
    final end = text.indexOf('</$name>');
    expect(start, isNonNegative, reason: 'no <$name>');
    return text.substring(start, end);
  }

  test('the manifest turns the backup on with the rules', () {
    final manifest = File('$android/AndroidManifest.xml').readAsStringSync();
    expect(manifest, contains('android:allowBackup="true"'));
    expect(manifest, contains('android:fullBackupContent="@xml/backup_rules"'));
    // The agent only writes down when the backup was taken; the rules
    // above still decide what goes.
    expect(manifest, contains('android:backupAgent=".LedgerBackupAgent"'));
    expect(manifest, contains('android:fullBackupOnly="true"'));
    expect(
      manifest,
      contains('android:dataExtractionRules="@xml/data_extraction_rules"'),
    );
  });

  test('only the copy goes to the cloud backup', () {
    final rules = read('data_extraction_rules.xml');
    expect(included(section(rules, 'cloud-backup')), onlyTheCopy);
  });

  test('only the copy moves to a new phone', () {
    final rules = read('data_extraction_rules.xml');
    expect(included(section(rules, 'device-transfer')), onlyTheCopy);
  });

  test('Android 11 and earlier take only the copy too', () {
    expect(included(read('backup_rules.xml')), onlyTheCopy);
  });

  test('the copy is where the app writes it', () {
    final folder = File('lib/src/core/platform/ledger_folder.dart')
        .readAsStringSync();
    expect(
      folder,
      contains(r"'${directory.path}/${AppFiles.cloud}/${AppFiles.cloudCopy}'"),
    );
    expect('file:${AppFiles.cloud}/', onlyTheCopy.single);
  });
}
