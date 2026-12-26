import 'package:flutter/widgets.dart';

import 'place_colors.dart';
import 'scene_art_asia.dart';
import 'scene_art_europe.dart';
import 'scene_art_far.dart';
import 'scene_brush.dart';

export 'place_colors.dart' show SceneColors;

/// How the place of each currency is drawn, by its code.
final Map<String, void Function(SceneBrush b)> sceneArt = {
  ...asiaScenes,
  ...europeScenes,
  ...farScenes,
};

/// A postcard of the country whose currency is [code]: a landmark of it at
/// the foot, all in the blues of one sky with one warm light, [chosen] at
/// dusk; [child] is written on the sky over it. The picture is as wide as
/// the card whatever that is, a [wide] one with more round the landmark.
/// Read by no screen reader; [child] says what it is.
class SceneView extends StatelessWidget {
  const SceneView(
    this.code, {
    super.key,
    this.chosen = false,
    this.wide = false,
    this.child,
  });

  final String code;
  final bool chosen;
  final bool wide;
  final Widget? child;

  /// The currencies there is a picture for.
  static Iterable<String> get codes => sceneArt.keys;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: ScenePainter(code, chosen: chosen, wide: wide),
    child: child,
  );
}

/// What [SceneView] paints: a plain sky for a place there is no picture
/// of.
class ScenePainter extends CustomPainter {
  const ScenePainter(this.code, {required this.chosen, required this.wide});

  final String code;
  final bool chosen;
  final bool wide;

  /// How many units across a picture is drawn in.
  static const _card = 200.0;
  static const _head = 230.0;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final colors = chosen ? SceneColors.chosen : SceneColors.plain;
    final across = wide ? _head : _card;
    final zoom = size.width / across;
    final sky = Offset.zero & size;
    canvas
      ..save()
      ..clipRect(sky)
      ..drawRect(
        sky,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [colors.above, colors.below],
            stops: const [SceneColors.clear, 1],
          ).createShader(sky),
      )
      ..scale(zoom);
    sceneArt[code]?.call(
      SceneBrush(
        canvas,
        width: across,
        ground: size.height / zoom,
        colors: colors,
        wide: wide,
      ),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(ScenePainter old) =>
      old.code != code || old.chosen != chosen || old.wide != wide;
}
