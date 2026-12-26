import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

/// What was drawn, to look a point's colour up in.
final class Drawn {
  const Drawn(this.width, this.height, this._bytes);

  final int width;
  final int height;
  final Uint8List _bytes;

  /// The colour at ([x], [y]), each from 0 to 1 across and down.
  Color at(double x, double y) =>
      pixel((x * (width - 1)).round(), (y * (height - 1)).round());

  Color pixel(int x, int y) {
    final i = (y * width + x) * 4;
    return Color.fromARGB(
      _bytes[i + 3],
      _bytes[i],
      _bytes[i + 1],
      _bytes[i + 2],
    );
  }

  /// The colours along the row [y] down.
  List<Color> row(int y) => [for (var x = 0; x < width; x++) pixel(x, y)];

  /// Whether nothing shows through anywhere.
  bool get solid =>
      [for (var i = 3; i < _bytes.length; i += 4) _bytes[i]]
          .every((alpha) => alpha == 0xFF);

  /// How many of its points differ from [other]'s, from 0 to 1.
  double apartFrom(Drawn other) {
    var apart = 0;
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        if (!near(pixel(x, y), other.pixel(x, y))) apart++;
      }
    }
    return apart / (width * height);
  }
}

/// Whether [a] and [b] are the same colour but for an edge's rounding.
bool near(Color a, Color b) =>
    (a.r - b.r).abs() < 0.03 &&
    (a.g - b.g).abs() < 0.03 &&
    (a.b - b.b).abs() < 0.03;

/// What [draw] draws, [width] by [height].
Future<Drawn> drawn(
  int width,
  int height,
  void Function(ui.Canvas canvas) draw,
) async {
  final recorder = ui.PictureRecorder();
  draw(ui.Canvas(recorder));
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  final bytes = await image.toByteData();
  image.dispose();
  picture.dispose();
  return Drawn(width, height, bytes!.buffer.asUint8List());
}
