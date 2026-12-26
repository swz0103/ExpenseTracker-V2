import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Android shows nothing of its own before the opening animation: the
/// start screen is the app's paper colour with no icon, on every version
/// and in both themes, so the animation seems to be the first thing shown.
void main() {
  const res = 'android/app/src/main/res';

  // One for every version: the app starts at Android 7 (API 24), so a
  // drawable-v21 copy would be the only one ever read.
  test('drawable/launch_background is the paper colour alone', () {
    final text = File('$res/drawable/launch_background.xml').readAsStringSync();
    expect(text, contains('@color/launch_background'));
    expect(text.contains('<bitmap'), isFalse);
    expect(text.contains('ic_launcher'), isFalse);
    expect(Directory('$res/drawable-v21').existsSync(), isFalse);
  });

  for (final dir in ['values-v31', 'values-night-v31']) {
    test('$dir: the Android 12 start screen has no icon', () {
      final text = File('$res/$dir/styles.xml').readAsStringSync();
      expect(
        text,
        contains(
          '<item name="android:windowSplashScreenBackground">'
          '@color/launch_background</item>',
        ),
      );
      expect(
        text,
        contains(
          '<item name="android:windowSplashScreenAnimatedIcon">'
          '@android:color/transparent</item>',
        ),
      );
    });
  }

  for (final dir in [
    'values',
    'values-night',
    'values-v31',
    'values-night-v31',
  ]) {
    test('$dir: nothing flashes between the start and the first frame', () {
      final text = File('$res/$dir/styles.xml').readAsStringSync();
      final normal = text.substring(text.indexOf('name="NormalTheme"'));
      expect(
        normal,
        contains(
          '<item name="android:windowBackground">'
          '@color/launch_background</item>',
        ),
      );
    });

    // Seen on a phone (2026-12-25): a green frame round the whole app, its
    // status bar and all, which Android draws on what has the focus.
    test('$dir: Android draws no focus frame of its own round the app', () {
      final text = File('$res/$dir/styles.xml').readAsStringSync();
      final normal = text.substring(text.indexOf('name="NormalTheme"'));
      expect(
        normal,
        matches(
          RegExp('"android:defaultFocusHighlightEnabled"[^>]*>false</item>'),
        ),
      );
    });
  }
}
