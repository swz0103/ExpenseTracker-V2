import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/widgets.dart';

import 'spacing.dart';
import 'theme.dart';

/// How many of the picture's pixels stand for one of the screen's.
const _sharp = 3.0;

/// What the `RepaintBoundary` keyed [key] shows, as a PNG at three times
/// the screen's size, so it stays sharp when shared; null when it is not
/// on the screen. What is drawn must bring its own ground: past it the
/// picture is clear. [title] is written over it, on the page's ground:
/// what the page says above the part saved, such as 2026 年 10 月.
Future<Uint8List?> pictureOf(GlobalKey key, {String? title}) async {
  final context = key.currentContext;
  final shown = context?.findRenderObject();
  if (context == null || shown is! RenderRepaintBoundary) return null;
  final style = DefaultTextStyle.of(context).style;
  final bare = await shown.toImage(pixelRatio: _sharp);
  final image = title == null ? bare : await _titled(bare, title, style);
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data?.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}

/// [picture] under [title], written in the font of [style]; [picture] is
/// let go.
Future<ui.Image> _titled(ui.Image picture, String title, TextStyle style) {
  final width = picture.width.toDouble();
  final words = TextPainter(
    text: TextSpan(
      text: title,
      style: style.copyWith(
        fontSize: TextSize.heading,
        fontWeight: FontWeight.w800,
        color: AppColors.ink,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: width / _sharp - Space.s4 * 2);
  final above = (words.height + Space.s4 * 2) * _sharp;
  final height = picture.height + above;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..drawRect(
      Rect.fromLTWH(0, 0, width, height),
      Paint()..color = AppColors.paper,
    )
    ..drawImage(picture, Offset(0, above), Paint())
    ..scale(_sharp);
  words
    ..paint(canvas, const Offset(Space.s4, Space.s4))
    ..dispose();
  final drawn = recorder.endRecording();
  return drawn.toImage(width.round(), height.ceil()).whenComplete(() {
    drawn.dispose();
    picture.dispose();
  });
}
