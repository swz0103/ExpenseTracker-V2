import 'dart:io';

import 'package:design/widget_colors.dart';
import 'package:flutter_test/flutter_test.dart';

/// The home-screen widgets are drawn twice: by Android from
/// res/values*/colors.xml, and by the app, where 設定 and the preview show
/// them, from [WidgetColors]. Both have the same colours by the same
/// names, light and dark.
void main() {
  Map<String, String> written(String dir) => {
    for (final match
        in RegExp('<color name="widget_([a-z_]+)">(#[0-9A-F]{6})</color>')
            .allMatches(
              File('android/app/src/main/res/$dir/colors.xml')
                  .readAsStringSync(),
            ))
      match[1]!: match[2]!,
  };

  String hex(int value) =>
      '#${(value & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

  test('light', () {
    expect(written('values'), {
      for (final MapEntry(:key, :value) in WidgetColors.all.entries)
        key: hex(value.light),
    });
  });

  test('dark', () {
    expect(written('values-night'), {
      for (final MapEntry(:key, :value) in WidgetColors.all.entries)
        key: hex(value.darkValue),
    });
  });
}
