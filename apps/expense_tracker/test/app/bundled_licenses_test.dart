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

  test('the native library, the fonts, the icons and the app itself have their '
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
    expect(await textOf('Tabler Icons'), contains('MIT License'));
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

  group('LOW-5 (review 120): the NOTICE files of the Android libraries', () {
    test('were read from every library the lockfile packages', () {
      final json = jsonDecode(
        File(BundledLicenses.noticeFiles).readAsStringSync(),
      ) as Map<String, Object?>;
      expect(
        json['checked'],
        _releaseLibraries()..sort(),
        reason:
            'the Android libraries changed: run python3 tool/notice_files.py '
            'in apps/expense_tracker and commit what it writes',
      );
    });

    test('each is listed on the license page under its library', () {
      final notices = BundledLicenses.noticesOf(
        jsonEncode({
          'checked': ['com.google.code.gson:gson:2.10.1', 'x.y:z:1'],
          'notices': {
            'com.google.code.gson:gson:2.10.1': 'Gson\nCopyright Google',
            'x.y:z:1': 'Gson\nCopyright Google',
          },
        }),
      );
      expect(notices, {
        'Gson\nCopyright Google': [
          'Gson (com.google.code.gson:gson:2.10.1)',
          'x.y:z:1',
        ],
      });
      expect(
        () => BundledLicenses.noticesOf('{"notices": {"a:b:1": 1}}'),
        throwsFormatException,
      );
    });

    test('the license page reads them', () async {
      // Review 124 LOW-7: the committed file has no notice today, so a
      // bundle whose file has one shows the page reads it at all.
      final fixture = _NoticeFixture(
        jsonEncode({
          'checked': ['x.y:z:1'],
          'notices': {'x.y:z:1': 'Fixture NOTICE\nCopyright Fixture'},
        }),
      );
      final read = await BundledLicenses.entries(fixture).toList();
      final listed = read.where((e) => e.packages.contains('x.y:z:1'));
      expect(listed, hasLength(1));
      expect(
        listed.single.paragraphs.map((p) => p.text).join('\n'),
        contains('Fixture NOTICE'),
      );
      expect(fixture.asked, contains(BundledLicenses.noticeFiles));

      final entries = await BundledLicenses.entries(rootBundle).toList();
      final kept =
          (jsonDecode(File(BundledLicenses.noticeFiles).readAsStringSync())
                  as Map<String, Object?>)['notices']
              as Map<String, Object?>;
      for (final text in kept.values) {
        expect(
          entries.where(
            (e) => e.paragraphs
                .map((p) => p.text)
                .join('\n')
                .contains((text as String).split('\n').first),
          ),
          isNotEmpty,
        );
      }
    });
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

  test('MED-2 (review 120): the additional permission covers every non-free '
      'Google group the release packages, in both languages, and leaves '
      'the app\'s own source under GPL-3.0', () {
    final text = File('../../LICENSE-EXCEPTION.md').readAsStringSync();
    final quotes = [
      for (final line in text.split('\n'))
        if (line.startsWith('> ')) line,
    ];
    expect(quotes, hasLength(2), reason: 'the Chinese and English terms');
    final (chinese, english) = (quotes[0], quotes[1]);
    final groups = {
      for (final library in _releaseLibraries())
        for (final group in const [
          'com.google.android.gms',
          'com.google.mlkit',
          'com.google.android.odml',
        ])
          if (library.startsWith('$group:')) group,
    };
    expect(groups, hasLength(3));
    for (final group in groups) {
      expect(chinese, contains('`$group`'));
      expect(english, contains('`$group`'));
    }
    expect(chinese, contains('ML Kit'));
    expect(english, contains('ML Kit'));
    // Only the libraries' parts are under their own terms, never the
    // whole combined work.
    expect(chinese, isNot(contains('依該程式庫各自的授權條款傳遞')));
    expect(chinese, contains('其中該程式庫的部分依其各自的授權條款'));
    expect(english, contains('shall include the source code of the covered'));
    // Review 127 LOW-3: the covered work's source, as the English says,
    // not narrowed to the Program's own (a modified version's changes
    // are covered work too).
    expect(chinese, isNot(contains('也就是')));
    expect(chinese, isNot(contains('本程式自己的原始碼')));
    expect(
      File('assets/licenses/Google-terms.txt').readAsStringSync(),
      isNot(contains("the app's own")),
    );
    // Review 124 LOW-6: the Chinese says what the English says. One
    // condition, modifying by linking or combining, of the Program or any
    // covered work; the libraries' own licensed parts; and Play services
    // not read as one of the ML Kit libraries.
    expect(english, contains('or any covered work, by linking or combining'));
    expect(chinese, contains('如果你藉由將本程式或任何受涵蓋作品與'));
    expect(chinese, contains('連結或結合來修改它'));
    expect(chinese, isNot(contains('如果你修改本程式，或把它')));
    expect(
      english,
      contains('containing parts covered by the terms of their own licenses'),
    );
    expect(chinese, contains('而該程式庫含有受其各自授權條款涵蓋的部分'));
    expect(english, contains('the source code of the covered work'));
    expect(chinese, contains('須包含受涵蓋作品的原始碼'));
    expect(
      english,
      contains(
        'Google Play services libraries (`com.google.android.gms`), '
        'ML Kit libraries (`com.google.mlkit`, `com.google.android.odml`)',
      ),
    );
    expect(
      chinese,
      contains(
        '程式庫（`com.google.android.gms`）、ML Kit 程式庫'
        '（`com.google.mlkit`、`com.google.android.odml`）',
      ),
    );
    // What is not in the English is not in the Chinese terms either: the
    // note on extending the permission is outside both, in both languages.
    expect(chinese, isNot(contains('延伸')));
    expect(english, isNot(contains('extend')));
    expect(text, contains('可以把這項附加許可延伸到你的版本'));
    expect(text, contains('extend this additional permission to your version'));
    // The list of the libraries used names every ML Kit one packaged.
    for (final library in _releaseLibraries()) {
      if (library.startsWith('com.google.mlkit:') ||
          library.startsWith('com.google.android.odml:')) {
        final name = library.substring(0, library.lastIndexOf(':'));
        expect(text, contains(name));
        expect(
          File('assets/licenses/Google-terms.txt').readAsStringSync(),
          contains(name.split(':')[1]),
        );
      }
    }
    expect(
      File('assets/licenses/Google-terms.txt')
          .readAsStringSync()
          .replaceAll(RegExp(r'\s+'), ' '),
      allOf(
        contains('Google Play services libraries (com.google.android.gms)'),
        contains(
          'ML Kit libraries (com.google.mlkit, com.google.android.odml)',
        ),
        contains('or any covered work'),
        contains('GPL-3.0'),
      ),
    );
    final readme = File('../../README.md').readAsStringSync();
    expect(
      readme,
      allOf(
        contains('任何受涵蓋作品'),
        contains('Google Play 服務（`com.google.android.gms`）'),
        contains('ML Kit（`com.google.mlkit`、`com.google.android.odml`）'),
      ),
    );
  });
}

/// The app's assets, with [noticeFiles] in place of notice-files.json.
class _NoticeFixture extends CachingAssetBundle {
  _NoticeFixture(this.noticeFiles);

  final String noticeFiles;
  final asked = <String>[];

  @override
  Future<ByteData> load(String key) async {
    asked.add(key);
    if (key == BundledLicenses.noticeFiles) {
      return ByteData.sublistView(utf8.encode(noticeFiles));
    }
    return rootBundle.load(key);
  }
}
