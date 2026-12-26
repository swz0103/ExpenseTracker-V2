import 'package:design/theme.dart';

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

  testWidgets('its title is written over it, on the page\'s ground', (
    tester,
  ) async {
    final key = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: RepaintBoundary(
            key: key,
            child: const SizedBox(
              width: 200,
              height: 10,
              child: ColoredBox(color: Color(0xFF008080)),
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(() async {
      final png = await pictureOf(key, title: '2026 年 10 月');
      final codec = await ui.instantiateImageCodec(png!);
      final image = (await codec.getNextFrame()).image;
      expect(image.width, 600);
      expect(image.height, greaterThan(30 + TextSize.heading * 3));
      final data = await image.toByteData();
      int at(int x, int y) => data!.getUint32((y * image.width + x) * 4);
      expect(at(2, 2), AppColors.paper.toARGB32() << 8 & 0xFFFFFFFF | 0xFF);
      expect(at(300, image.height - 10), 0x008080FF);
      image.dispose();
      codec.dispose();
    });
  });
}
