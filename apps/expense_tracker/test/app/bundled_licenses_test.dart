// SEC-01: what the APK carries beyond the Dart packages has its license on
// 關於 › 開源授權, and nothing new is packaged without one.
import 'dart:convert';
import 'dart:io';

import 'package:expense_tracker/src/app/bundled_licenses.dart';
import 'package:expense_tracker/src/core/messages/legal_messages.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// The libraries a release build packages: `group:artifact:version` of
/// each line of the lockfile the release classpaths name.
List<String> _releaseLibraries() => [
  for (final line in File('android/app/gradle.lockfile').readAsLinesSync())
    if (!line.startsWith('#') && line.contains('='))
      if (line
          .split('=')[1]
          .split(',')
          .any(
            (c) =>
                c == 'sideloadReleaseRuntimeClasspath' ||
                c == 'playReleaseRuntimeClasspath',
          ))
        line.split('=')[0],
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<String> textOf(String package) async {
    final entries = await BundledLicenses.entries(rootBundle).toList();
    return [
      for (final entry in entries)
        if (entry.packages.contains(package))
          for (final paragraph in entry.paragraphs) paragraph.text,
    ].join('\n');
  }

  test('the native library, the fonts and the app itself have their '
      'license texts', () async {
    expect(await textOf('SQLCipher'), contains('ZETETIC LLC'));
    expect(
      await textOf('OpenSSL'),
      allOf(
        contains('The OpenSSL Project Authors'),
        contains('Apache License'),
      ),
    );
    expect(await textOf('SQLite'), contains('public domain'));
    expect(await textOf('Noto Sans TC'), contains('SIL OPEN FONT LICENSE'));
    expect(await textOf('Nunito'), contains('SIL OPEN FONT LICENSE'));
    expect(
      await textOf(LicenseWords.appPackage),
      allOf(
        contains('GNU GENERAL PUBLIC LICENSE'),
        contains('Additional permission under GNU GPL version 3 section 7'),
      ),
    );
  });

  test('the Android libraries and what Google built into its own are '
      'listed', () async {
    expect(await textOf('AndroidX'), contains('Apache License'));
    expect(await textOf('Kotlin'), contains('Apache License'));
    expect(
      await textOf('Google Play services'),
      contains('developer.android.com/studio/terms'),
    );
    expect(await textOf('ML Kit'), contains('ml-kit/terms'));
    // Read from the AARs by tool/google_notices.py.
    expect(await textOf('Protocol Buffers'), isNotEmpty);
    expect(await textOf('Dagger'), isNotEmpty);
  });

  test('registering adds them to the license page once', () async {
    LicenseRegistry.reset();
    addTearDown(LicenseRegistry.reset);
    BundledLicenses.register();
    BundledLicenses.register();
    final listed = await LicenseRegistry.licenses.toList();
    expect(listed.where((e) => e.packages.contains('SQLCipher')), hasLength(1));
  });

  test('every Android library a release packages has its notice', () {
    final libraries = _releaseLibraries();
    expect(libraries, isNotEmpty);
    final listed = {
      for (final notice in BundledLicenses.notices) ...notice.packages,
    };
    for (final library in libraries) {
      final names = [
        for (final MapEntry(key: start, value: name)
            in BundledLicenses.androidLibraries.entries)
          if (library.startsWith(start)) name,
      ];
      expect(
        names,
        isNotEmpty,
        reason:
            '$library is packaged without a notice: add its license to '
            'BundledLicenses (and its text under assets/licenses)',
      );
      expect(listed, containsAll(names));
    }
  });

  test('the notices inside Google libraries were read from the versions '
      'the lockfile packages', () {
    const groups = [
      'com.google.android.gms:',
      'com.google.mlkit:',
      'com.google.android.odml:',
      'com.google.android.datatransport:',
      'com.google.firebase:',
    ];
    final google = [
      for (final library in _releaseLibraries())
        if (groups.any(library.startsWith)) library,
    ]..sort();
    final json = jsonDecode(
      File(BundledLicenses.googleNotices).readAsStringSync(),
    ) as Map<String, Object?>;
    expect(
      json['checked'],
      google,
      reason:
          'the Google libraries changed: run python3 tool/google_notices.py '
          'in apps/expense_tracker and commit what it writes',
    );
  });

  test('the app license assets are the repository LICENSE files', () {
    expect(
      File('assets/licenses/GPL-3.0.txt').readAsStringSync(),
      File('../../LICENSE').readAsStringSync(),
    );
    expect(
      File('assets/licenses/LICENSE-EXCEPTION.md').readAsStringSync(),
      File('../../LICENSE-EXCEPTION.md').readAsStringSync(),
    );
  });
}
