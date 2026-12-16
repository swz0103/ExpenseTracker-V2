import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/painting.dart';

import 'theme.dart' show appFont;

/// Lays out one line of [text] for painting on a canvas. Canvas text
/// inherits nothing, so the app's font is named outright ([appFont]).
TextPainter layoutText(String text, TextStyle style, {double? maxWidth}) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: appFont.merge(style)),
    textDirection: TextDirection.ltr,
    maxLines: 1,
    ellipsis: '…',
  );
  painter.layout(maxWidth: maxWidth ?? double.infinity);
  debugLaidOutText?.add(painter);
  return painter;
}

/// Every painter [layoutText] lays out while set: for a test that counts
/// a chart's text layouts and that each is disposed once painted
/// (`TextPainter.debugDisposed`; review 155).
@visibleForTesting
List<TextPainter>? debugLaidOutText;

/// Paints [text] so that its [anchor] point lands on [at]: (0, 0) is the
/// top left of the text, (0.5, 0.5) its centre.
void paintText(
  Canvas canvas,
  String text,
  TextStyle style,
  Offset at, {
  Offset anchor = const Offset(0.5, 0.5),
  double? maxWidth,
}) {
  final painter = layoutText(text, style, maxWidth: maxWidth);
  final size = painter.size;
  final corner = Offset(size.width * anchor.dx, size.height * anchor.dy);
  painter.paint(canvas, at - corner);
  painter.dispose();
}
