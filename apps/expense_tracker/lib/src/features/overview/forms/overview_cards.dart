import 'dart:async';

import 'package:flutter/material.dart';

import 'package:design/design_system.dart';
import 'package:design/dialogs.dart' show tell;
import 'package:design/glyphs.dart';
import 'package:design/settings_colors.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';

import '../../../core/messages/trade_messages.dart';
import '../../../core/messages/widget_messages.dart';
import '../../../core/platform/preference_choices.dart';
import 'overview_editor.dart';
import 'widget_face.dart';
import 'widget_sketch.dart';

/// 總覽's cards in 設定 › 外觀與操作: what the home-screen widget shows and
/// the blocks. 總覽 draws them and `app/` hands them to the settings, which
/// import no other feature (rule A2, review 138 R138-4).
///
/// [pinWidget] puts a widget on the home screen, false when the phone
/// cannot; none in the preview, where they are only named.
List<Widget> overviewCards(
  OverviewSettings overview, {
  Future<bool> Function(HomeWidgetKind kind)? pinWidget,
}) => [_HomeWidgetCard(overview, pinWidget), _BlocksCard(overview)];

/// 桌面小工具: what the home-screen widget 本月概況 shows.
class _HomeWidgetCard extends StatelessWidget {
  const _HomeWidgetCard(this.overview, this.pinWidget);

  final OverviewSettings overview;
  final Future<bool> Function(HomeWidgetKind kind)? pinWidget;

  /// What the home-screen widget 本月概況 shows, each choice as it looks.
  void _pick(BuildContext context) {
    showCenterPanel(
      context,
      glyph: Glyph.overview,
      color: SettingsColors.widget,
      title: AppearanceWords.homeWidget,
      body: (context) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Who can see the figures: read whole, so not the one line under
          // the title.
          const Text(AppearanceWords.homeWidgetDetail, style: mutedBody),
          const SizedBox(height: Space.s4),
          ListenableBuilder(
            listenable: overview.watch(const {OverviewTopic.homeWidget}),
            builder: (context, _) => _WidgetChoices(
              current: overview.widgetFigures,
              onPick: (f) => overview.update(widgetFigures: f),
            ),
          ),
          const SizedBox(height: Space.s4),
          _Place(pinWidget),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SettingCard(
      topic: AppearanceTopics.homeWidget,
      glyph: Glyph.overview,
      color: SettingsColors.widget,
      title: AppearanceWords.homeWidget,
      detail: overview.widgetFigures.label,
      onTap: () => _pick(context),
    );
  }
}

/// 總覽的區塊: their order, and which are shown.
class _BlocksCard extends StatelessWidget {
  const _BlocksCard(this.overview);

  final OverviewSettings overview;

  @override
  Widget build(BuildContext context) {
    return SettingCard(
      topic: AppearanceTopics.blocks,
      glyph: Glyph.list,
      color: SettingsColors.sections,
      title: AppearanceWords.blocks,
      detail: AppearanceWords.blocksDetail,
      onTap: () => editOverview(context, overview),
    );
  }
}

/// The three choices for 本月概況: how it looks with the chosen one, with
/// made-up figures, over the three side by side.
class _WidgetChoices extends StatelessWidget {
  const _WidgetChoices({required this.current, required this.onPick});

  final WidgetFigures current;
  final ValueChanged<WidgetFigures> onPick;

  static const _samples = <WidgetFigures, Map<String, Object?>?>{
    WidgetFigures.amounts: {
      'shortLabel': AppearanceWords.sampleLeft,
      'shortFigure': '7,660',
      'progress': 62,
      'pace': 77,
    },
    WidgetFigures.percent: {
      'shortLabel': AppearanceWords.sampleBudget,
      'shortFigure': AppearanceWords.sampleUsed,
      'progress': 62,
      'pace': 77,
    },
    WidgetFigures.off: null,
  };

  @override
  Widget build(BuildContext context) {
    final choices = _samples.keys.toList();
    return GroupBox(
      padding: const EdgeInsets.all(Space.s3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ExcludeSemantics(
            child: IgnorePointer(child: WidgetRow(snapshot: _samples[current])),
          ),
          const SizedBox(height: Space.s1),
          Segments(
            labels: [for (final f in choices) f.short],
            selected: choices.indexOf(current),
            selectedColor: deepOf(SettingsColors.widget),
            onChanged: (i) => onPick(choices[i]),
          ),
        ],
      ),
    );
  }
}

/// 加到桌面: every widget there is, each put on the home screen with a tap.
class _Place extends StatelessWidget {
  const _Place(this.pinWidget);

  final Future<bool> Function(HomeWidgetKind kind)? pinWidget;

  Future<void> _put(BuildContext context, HomeWidgetKind kind) async {
    final put = await pinWidget?.call(kind) ?? false;
    if (put || !context.mounted) return;
    await tell(context, kind.label, WidgetWords.placeByHand);
  }

  @override
  Widget build(BuildContext context) {
    // Two side by side leave large words no room for a name.
    final across = largeText(context) ? 1 : 2;
    const kinds = HomeWidgetKind.values;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          WidgetWords.place,
          style: TextStyle(
            fontSize: TextSize.body,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: Space.s1),
        const Text(WidgetWords.placeNote, style: mutedBody),
        for (var i = 0; i < kinds.length; i += across) ...[
          const SizedBox(height: Space.s2),
          Row(
            children: [
              for (var j = i; j < i + across; j++) ...[
                if (j > i) const SizedBox(width: Space.s2),
                Expanded(
                  child: j < kinds.length
                      ? _card(context, kinds[j])
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }

  Widget _card(BuildContext context, HomeWidgetKind kind) =>
      _PlaceCard(kind, onTap: () => unawaited(_put(context, kind)));
}

/// One widget to put on the home screen: a small drawing of it over its
/// name and ＋. What it shows, the phone says of it as it is put there,
/// and a screen reader here.
class _PlaceCard extends StatelessWidget {
  _PlaceCard(this.kind, {required this.onTap})
    : super(key: Keys.placeWidget(kind.name));

  final HomeWidgetKind kind;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ReadAsButton(
    label: '${WidgetWords.place} ${kind.label}，${kind.about}',
    onTap: onTap,
    child: Material(
      color: AppColors.group,
      borderRadius: BorderRadius.circular(Radii.large),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Space.s3,
            Space.s3,
            Space.s2,
            Space.s2,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 48,
                // Large words leave a card narrower than its picture.
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: WidgetSketch(kind),
                ),
              ),
              const SizedBox(height: Space.s1),
              Row(
                children: [
                  Expanded(child: OneLine(kind.label, style: _cardName)),
                  const SizedBox(width: Space.s1),
                  GlyphIcon(Glyph.add, color: SettingsColors.widget, size: 16),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

const _cardName = TextStyle(
  fontSize: TextSize.small,
  fontWeight: FontWeight.w700,
);
