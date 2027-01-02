import 'dart:io';
import 'dart:ui' as ui;

import 'package:design/theme.dart';
import 'package:expense_tracker/src/app/demo/seed_lottery.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../test/support/android_text_scale.dart';
import '../../test/support/past_book.dart';
import '../../test/support/places.dart';
import '../../test/support/recap_book.dart';

/// A picture of every page in test/support/places.dart, light and dark, on a
/// 360 × 800 dp phone at twice its density, into `$SHOTS_OUT` (default
/// build/screenshots): what CI keeps beside each build to look at a page
/// without a phone.
///
///     flutter test tool/screenshots
///
/// `SHOTS_ONLY` takes the names of the pages to draw, comma-separated;
/// `SHOTS_HEIGHT` a taller page, to see all of it; `SHOTS_TEXT=200` the
/// words at Android's largest text size.
void main() {
  setUpAll(loadFonts);
  final out = Directory(
    Platform.environment['SHOTS_OUT'] ?? 'build/screenshots',
  )..createSync(recursive: true);
  final only = Platform.environment['SHOTS_ONLY']?.split(',').toSet();
  final largest = Platform.environment['SHOTS_TEXT'] == '200';
  final all = [
    for (final (name, taps) in places) (name, taps, null),
    for (final (name, taps) in recapPaths) (name, taps, recapLedger),
    for (final (name, taps) in foreignPaths) (name, taps, foreignLedger),
    for (final (name, taps) in pastPaths) (name, taps, pastLedger),
    for (final (name, taps) in [...lotteryPaths, ...ratePaths, ...capturePaths])
      (name, taps, previewLedger),
    for (final (name, taps) in tradePaths) (name, taps, tradesLedger),
  ];
  for (final (i, (name, taps, book)) in all.indexed) {
    if (only != null && !only.contains(name)) continue;
    for (final dark in [false, true]) {
      final shade = dark ? 'dark' : 'light';
      testWidgets('$name, $shade', (tester) async {
        Shade.dark = dark;
        addTearDown(() => Shade.dark = false);
        // Shadows as on a phone: a test draws them as solid black edges.
        debugDisableShadows = false;
        final key = GlobalKey();
        final height = double.tryParse(
          Platform.environment['SHOTS_HEIGHT'] ?? '',
        );
        await show(
          tester,
          360,
          largest ? 2 : 1,
          height: height ?? 800,
          key: key,
          book: book?.call(),
          scaler: largest ? const AndroidTextScaler200() : null,
        );
        await go(tester, taps, scroll: true);
        await tester.runAsync(() async {
          final box =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final image = await box.toImage(pixelRatio: 2);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          final number = '${i + 1}'.padLeft(2, '0');
          File('${out.path}/$number $name $shade.png')
              .writeAsBytesSync(png!.buffer.asUint8List());
        });
        debugDisableShadows = true;
      });
    }
  }
}
