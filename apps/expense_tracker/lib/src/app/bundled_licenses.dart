import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:design/theme.dart' show appFont;

import '../core/messages/legal_messages.dart';

/// One notice the license page lists: the components it covers and the
/// asset files that make up its text, in order.
typedef BundledNotice = ({List<String> packages, List<String> assets});

/// The licenses of what the APK carries that Flutter's own list (the Dart
/// packages' LICENSE files, NOTICES) does not know (SEC-01): the app's own
/// GPL-3.0, the native SQLCipher with the OpenSSL and SQLite inside it,
/// the two fonts, the Tabler icons, the Android libraries Gradle packages
/// (android/app/gradle.lockfile) and the open-source parts Google built
/// into its own (tool/google_notices.py). Registered with
/// [LicenseRegistry] once as the app starts; read from the assets only
/// when the license page asks.
abstract final class BundledLicenses {
  static const _folder = 'assets/licenses';
  static const _apache = '$_folder/Apache-2.0.txt';

  /// What tool/google_notices.py wrote: the notices inside Google's own
  /// libraries, and which library versions it read them from.
  static const googleNotices = '$_folder/google-third-party.json';

  /// What tool/notice_files.py wrote: the NOTICE files (Apache-2.0
  /// section 4(d)) of the Android libraries a release packages, which
  /// the APK leaves out, and which library versions it read.
  static const noticeFiles = '$_folder/notice-files.json';

  /// The Android libraries, by their Maven coordinate's start, and the
  /// name each is listed under in [notices]. Every library the release
  /// build packages must start with one of these (bundled_licenses_test
  /// reads the lockfile), so a new one is not shipped without its notice.
  static const androidLibraries = {
    'androidx.': 'AndroidX',
    'org.jetbrains.kotlin:': 'Kotlin',
    'org.jetbrains.kotlinx:': 'kotlinx.coroutines',
    'org.jetbrains:annotations:': 'JetBrains Java Annotations',
    'org.jspecify:': 'JSpecify',
    'com.google.code.gson:': 'Gson',
    'com.google.crypto.tink:': 'Tink',
    'com.google.guava:': 'Guava',
    'com.google.errorprone:': 'Error Prone annotations',
    'com.google.code.findbugs:': 'JSR 305 annotations',
    'javax.inject:': 'javax.inject',
    'com.getkeepsafe.relinker:': 'ReLinker',
    'com.google.firebase:': 'Firebase components and encoders',
    'com.google.android.datatransport:': 'Google Data Transport',
    'com.google.android.gms:': 'Google Play services',
    'com.google.android.odml:': 'Google Play services',
    'com.google.mlkit:': 'ML Kit',
  };

  static final notices = <BundledNotice>[
    (
      packages: [LicenseWords.appPackage],
      assets: ['$_folder/LICENSE-EXCEPTION.md', '$_folder/GPL-3.0.txt'],
    ),
    (packages: ['SQLCipher'], assets: ['$_folder/SQLCipher.txt']),
    (packages: ['OpenSSL'], assets: ['$_folder/OpenSSL-NOTICE.txt', _apache]),
    (packages: ['SQLite'], assets: ['$_folder/SQLite.txt']),
    // Most of the marks a category or an account takes
    // (tool/glyphs_more.json).
    (packages: ['Tabler Icons'], assets: ['$_folder/Tabler-Icons.txt']),
    (packages: ['Noto Sans TC'], assets: ['fonts/OFL-NotoSansTC.txt']),
    // The font the theme names (appFont).
    (packages: [appFont.fontFamily!], assets: ['fonts/OFL-Nunito.txt']),
    (
      packages: [
        'AndroidX',
        'Kotlin',
        'kotlinx.coroutines',
        'JetBrains Java Annotations',
        'JSpecify',
        'Gson',
        'Tink',
        'Guava',
        'Error Prone annotations',
        'JSR 305 annotations',
        'javax.inject',
        'ReLinker',
        'Firebase components and encoders',
        'Google Data Transport',
      ],
      assets: [_apache],
    ),
    (
      packages: ['Google Play services', 'ML Kit'],
      assets: ['$_folder/Google-terms.txt'],
    ),
  ];

  static var _registered = false;

  /// Adds [entries] to Flutter's license page, once.
  static void register() {
    if (_registered) return;
    _registered = true;
    LicenseRegistry.addLicense(() => entries(rootBundle));
  }

  /// Every notice of [notices] and of [googleNotices], read from [bundle].
  static Stream<LicenseEntry> entries(AssetBundle bundle) async* {
    for (final notice in notices) {
      final texts = [
        for (final asset in notice.assets)
          await bundle.loadString(asset, cache: false),
      ];
      yield LicenseEntryWithLineBreaks(notice.packages, texts.join('\n\n'));
    }
    final google = await googleLibraries(bundle);
    for (final MapEntry(key: text, value: names) in google.entries) {
      yield LicenseEntryWithLineBreaks(names, text);
    }
    final files = noticesOf(await bundle.loadString(noticeFiles, cache: false));
    for (final MapEntry(key: text, value: names) in files.entries) {
      yield LicenseEntryWithLineBreaks(names, text);
    }
  }

  /// The NOTICE files of [json] (what [noticeFiles] holds): each text with
  /// the libraries it is the notice of, each listed under its name in
  /// [androidLibraries] and its Maven coordinate.
  static Map<String, List<String>> noticesOf(String json) {
    final decoded = jsonDecode(json);
    if (decoded case {'notices': final Map<String, Object?> notices}) {
      final byText = <String, List<String>>{};
      for (final MapEntry(key: library, value: text) in notices.entries) {
        if (text is! String) {
          throw FormatException('$noticeFiles: no text for $library');
        }
        final name = [
          for (final MapEntry(key: start, value: name)
              in androidLibraries.entries)
            if (library.startsWith(start)) name,
        ].firstOrNull;
        (byText[text] ??= []).add(name == null ? library : '$name ($library)');
      }
      return byText;
    }
    throw const FormatException('$noticeFiles: not the notices');
  }

  /// The notices inside Google's libraries: each text with the names of
  /// the components it covers.
  static Future<Map<String, List<String>>> googleLibraries(
    AssetBundle bundle,
  ) async {
    final decoded = jsonDecode(
      await bundle.loadString(googleNotices, cache: false),
    );
    if (decoded case {
      'texts': final List<Object?> texts,
      'libraries': final Map<String, Object?> libraries,
    }) {
      final byText = <String, List<String>>{};
      for (final MapEntry(key: name, value: index) in libraries.entries) {
        if (index is! int || index < 0 || index >= texts.length) {
          throw FormatException('$googleNotices: no text for $name');
        }
        if (texts[index] case final String text) {
          (byText[text] ??= []).add(name);
        }
      }
      return byText;
    }
    throw const FormatException('$googleNotices: not the notices');
  }
}
