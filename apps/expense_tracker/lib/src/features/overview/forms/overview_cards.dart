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

/// The three choices for 本月概況, each drawn one row high with made-up
/// figures, the chosen one framed and ticked.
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final f in _samples.keys) ...[
          _WidgetChoice(
            label: f.label,
            chosen: f == current,
            onTap: () => onPick(f),
            child: WidgetRow(snapshot: _samples[f]),
          ),
          const SizedBox(height: Space.s2),
        ],
      ],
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
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text(
        WidgetWords.place,
        style: TextStyle(fontSize: TextSize.body, fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: Space.s1),
      const Text(WidgetWords.placeNote, style: mutedBody),
      const SizedBox(height: Space.s2),
      for (final kind in HomeWidgetKind.values) ...[
        _PlaceRow(kind, onTap: () => unawaited(_put(context, kind))),
        const SizedBox(height: Space.s2),
      ],
    ],
  );
}

/// One widget to put on the home screen: its name, what it shows, and ＋.
class _PlaceRow extends StatelessWidget {
  _PlaceRow(this.kind, {required this.onTap})
    : super(key: Keys.placeWidget(kind.name));

  final HomeWidgetKind kind;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ReadAsButton(
    label: '${WidgetWords.place} ${kind.label}',
    onTap: onTap,
    child: Material(
      color: tintOf(SettingsColors.widget, 0.1),
      borderRadius: BorderRadius.circular(Radii.large),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Space.s4,
            vertical: Space.s2,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      kind.label,
                      style: const TextStyle(
                        fontSize: TextSize.body,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(kind.about, style: mutedBody),
                  ],
                ),
              ),
              const SizedBox(width: Space.s3),
              GlyphIcon(Glyph.add, color: SettingsColors.widget, size: 20),
            ],
          ),
        ),
      ),
    ),
  );
}

class _WidgetChoice extends StatelessWidget {
  const _WidgetChoice({
    required this.label,
    required this.chosen,
    required this.onTap,
    required this.child,
  });

  final String label;
  final bool chosen;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    const color = SettingsColors.widget;
    return ReadAsButton(
      selected: chosen,
      label: label,
      onTap: onTap,
      child: Material(
        color: tintOf(color, chosen ? 0.2 : 0.1),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.large),
          side: BorderSide(
            color: chosen && !Shade.dark ? color : Colors.transparent,
            width: 2,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              Space.s4,
              Space.s2,
              Space.s2,
              Space.s3,
            ),
            // The sample under the choice's name and switch, as wide as
            // the card: beside the switch, on a small phone, the widget's
            // row had no room for 10 月預算剩 or 7,660 (review 128).
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        style: const TextStyle(
                          fontSize: TextSize.body,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: Space.s2),
                    IgnorePointer(
                      child: TickSwitch(
                        value: chosen,
                        color: color,
                        label: label,
                        onChanged: null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Space.s2),
                IgnorePointer(child: child),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
