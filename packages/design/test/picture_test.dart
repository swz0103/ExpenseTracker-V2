import 'dart:ui' as ui;

import 'package:design/picture.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('what is behind the key as a PNG, three times as large', (
    tester,
  ) async {
    final key = GlobalKey();
    await tester.pumpWidget(
      Center(
        child: RepaintBoundary(
          key: key,
          child: const SizedBox(
            width: 20,
            height: 10,
            child: ColoredBox(color: Colors.teal),
          ),
        ),
      ),
    );
    await tester.runAsync(() async {
      final png = await pictureOf(key);
      final codec = await ui.instantiateImageCodec(png!);
      final image = (await codec.getNextFrame()).image;
      expect((image.width, image.height), (60, 30));
      image.dispose();
      codec.dispose();
    });
  });

  testWidgets('none when it is not on the screen, or is no picture', (
    tester,
  ) async {
    final key = GlobalKey();
    expect(await pictureOf(key), isNull);
    await tester.pumpWidget(SizedBox(key: key));
    expect(await pictureOf(key), isNull);
  });
}
