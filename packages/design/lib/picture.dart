import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/widgets.dart';

/// What the `RepaintBoundary` keyed [key] shows, as a PNG at three times
/// the screen's size, so it stays sharp when shared; null when it is not
/// on the screen. What is drawn must bring its own ground: past it the
/// picture is clear.
Future<Uint8List?> pictureOf(GlobalKey key) async {
  final shown = key.currentContext?.findRenderObject();
  if (shown is! RenderRepaintBoundary) return null;
  final image = await shown.toImage(pixelRatio: 3);
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data?.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}
