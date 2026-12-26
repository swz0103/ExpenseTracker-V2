import 'dart:math';

import 'package:flutter/widgets.dart';

import 'type.dart';

/// Grows the whole page with the phone's text size, not the words alone:
/// icons, buttons, gaps and cards keep their proportions (2026-12-25).
/// The page is laid out narrower and drawn larger, down to [least] wide;
/// what the text size still asks for past that is left to the words, and
/// to the icons beside them ([iconGrowth]). Words come out as large as the
/// phone asks for, whichever way they got there.
class PageZoom extends StatelessWidget {
  const PageZoom({super.key, required this.child});

  final Widget child;

  /// The narrowest a page is laid out: a phone of 360 grows by a quarter.
  static const least = 288.0;

  /// How much larger a page [width] wide is drawn under [scaler].
  static double of(TextScaler scaler, double width) => min(
    scaler.scale(TextSize.body) / TextSize.body,
    width / least,
  ).clamp(1, double.infinity).toDouble();

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final zoom = of(media.textScaler, media.size.width);
    final page = media.size / zoom;
    // The same widgets at every size: changing the phone's text size keeps
    // what is open and half written.
    return MediaQuery(
      data: zoom == 1
          ? media
          : media.copyWith(
              size: page,
              devicePixelRatio: media.devicePixelRatio * zoom,
              padding: media.padding / zoom,
              viewPadding: media.viewPadding / zoom,
              viewInsets: media.viewInsets / zoom,
              systemGestureInsets: media.systemGestureInsets / zoom,
              textScaler: ZoomedText(media.textScaler, zoom),
            ),
      child: FittedBox(
        alignment: Alignment.topLeft,
        child: SizedBox.fromSize(size: page, child: child),
      ),
    );
  }
}
