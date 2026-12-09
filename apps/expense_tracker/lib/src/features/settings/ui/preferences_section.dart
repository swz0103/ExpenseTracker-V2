import 'package:flutter/material.dart';

import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';

import '../../overview/forms/overview_editor.dart';
import '../../overview/forms/widget_face.dart';
import '../../../core/ledger/ledger.dart';
import '../../../core/messages/trade_messages.dart';
import '../../../core/platform/preferences.dart';
import '../../../core/platform/preference_choices.dart';

import 'package:design/settings_colors.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';

/// 外觀與操作: five cards: light or dark, the small vibrations (關, 輕 or
/// 標準), what the home-screen widget shows, the overview's blocks, and
/// the broker's discount a trade's fee is suggested at.
class AppearanceSection extends StatelessWidget {
  const AppearanceSection({
    super.key,
    required this.preferences,
    required this.overview,
    required this.book,
    required this.setBroker,
    required this.bookChanges,
  });

  final Preferences preferences;

  /// 總覽's blocks and what the home-screen widget shows, kept by 總覽.
  final OverviewSettings overview;

  /// The book's settings, which keep the broker's terms (D146); [setBroker]
  /// keeps new ones, and [bookChanges] tells when they changed.
  final BookSettingsReader book;
  final void Function(BrokerSettings) setBroker;
  final Listenable bookChanges;

  BrokerSettings get _broker => book.broker;

  void _setBroker({int? discount, int? minimumFee, int? oddLotFee}) =>
      setBroker(
        _broker.copyWith(
          discount: discount,
          minimumFee: minimumFee,
          oddLotFee: oddLotFee,
        ),
      );

  // What search finds here (N8): each topic marks its card.
  static const topics = [
    AppearanceTopics.look,
    AppearanceTopics.vibration,
    AppearanceTopics.homeWidget,
    AppearanceTopics.blocks,
    AppearanceTopics.discount,
    AppearanceTopics.minimumFee,
  ];

  /// Light, dark, or as the phone is, each as a small picture of a page.
  void _pickAppearance(BuildContext context) {
    showCenterPanel(
      context,
      glyph: Glyph.moon,
      color: SettingsColors.appearance,
      title: AppearanceWords.look,
      body: (context) => ListenableBuilder(
        listenable: preferences.watch(const {PreferenceTopic.look}),
        builder: (context, _) => Row(
          children: [
            for (final (i, a) in const [
              Appearance.light,
              Appearance.dark,
              Appearance.system,
            ].indexed) ...[
              if (i > 0) const SizedBox(width: Space.s2),
              Expanded(
                child: _LookChoice(
                  look: a,
                  chosen: a == preferences.appearance,
                  onTap: () => preferences.update(appearance: a),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// 關, 輕 or 標準: how heavy the taps felt in the hand are.
  void _pickVibration(BuildContext context) {
    showCenterPanel(
      context,
      glyph: Glyph.vibrate,
      color: SettingsColors.haptics,
      title: AppearanceWords.vibration,
      detail: AppearanceWords.vibrationDetail,
      body: (context) => ListenableBuilder(
        listenable: preferences.watch(const {PreferenceTopic.look}),
        builder: (context, _) => Segments(
          labels: [for (final v in Vibration.values) v.label],
          selected: preferences.vibration.index,
          selectedColor: SettingsColors.haptics,
          onChanged: (i) => preferences.update(vibration: Vibration.values[i]),
        ),
      ),
    );
  }

  /// What the home-screen widget 本月概況 shows, each choice as it looks.
  void _pickWidget(BuildContext context) {
    showCenterPanel(
      context,
      glyph: Glyph.overview,
      color: SettingsColors.widget,
      title: AppearanceWords.homeWidget,
      detail: AppearanceWords.homeWidgetDetail,
      body: (context) => ListenableBuilder(
        listenable: overview.watch(const {OverviewTopic.homeWidget}),
        builder: (context, _) => _WidgetChoices(
          current: overview.widgetFigures,
          onPick: (f) => overview.update(widgetFigures: f),
        ),
      ),
    );
  }

  /// The broker's discount the fee of a trade is suggested at, from the
  /// usual ones, in two rows.
  void _pickDiscount(BuildContext context) {
    showCenterPanel(
      context,
      glyph: Glyph.percent,
      color: SettingsColors.brokerDiscount,
      title: BrokerDiscountText.title,
      detail: BrokerDiscountText.detail,
      body: (context) => ListenableBuilder(
        listenable: bookChanges,
        builder: (context, _) => Column(
          children: [
            for (final (i, row) in BrokerDiscountText.rows.indexed) ...[
              if (i > 0) const SizedBox(height: Space.s2),
              Segments(
                labels: [for (final d in row) discountName(d)],
                selected: row.indexOf(_broker.discount),
                selectedColor: SettingsColors.brokerDiscount,
                onChanged: (k) => _setBroker(discount: row[k]),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// The broker's least fees (D136): a row for a board lot, one for an
  /// odd lot.
  void _pickMinimums(BuildContext context) {
    showCenterPanel(
      context,
      glyph: Glyph.percent,
      color: SettingsColors.brokerDiscount,
      title: BrokerMinimumText.title,
      detail: BrokerMinimumText.detail,
      body: (context) => ListenableBuilder(
        listenable: bookChanges,
        builder: (context, _) {
          final now = _broker.minimums;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, (label, fees, chosen, pick)) in [
                (
                  BrokerMinimumText.boardLot,
                  BrokerMinimumText.boardLots,
                  now.boardLot,
                  (int f) => _setBroker(minimumFee: f),
                ),
                (
                  BrokerMinimumText.oddLot,
                  BrokerMinimumText.oddLots,
                  now.oddLot,
                  (int f) => _setBroker(oddLotFee: f),
                ),
              ].indexed) ...[
                if (i > 0) const SizedBox(height: Space.s2),
                Text(label, style: mutedSmall),
                const SizedBox(height: Space.s1),
                Segments(
                  labels: [for (final f in fees) BrokerMinimumText.fee(f)],
                  selected: fees.indexOf(chosen),
                  selectedColor: SettingsColors.brokerDiscount,
                  onChanged: (k) => pick(fees[k]),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return CardGrid([
      SettingCard(
        topic: AppearanceTopics.look,
        glyph: Glyph.moon,
        color: SettingsColors.appearance,
        title: AppearanceWords.look,
        detail: preferences.appearance.label,
        onTap: () => _pickAppearance(context),
      ),
      SettingCard(
        topic: AppearanceTopics.vibration,
        glyph: Glyph.vibrate,
        color: SettingsColors.haptics,
        title: AppearanceWords.vibration,
        detail: preferences.vibration.label,
        value: preferences.vibration != Vibration.off,
        // The tick turns it off, or back on as 標準; the card offers all
        // three.
        onChanged: (on) => preferences.update(
          vibration: on ? Vibration.standard : Vibration.off,
        ),
        onTap: () => _pickVibration(context),
      ),
      SettingCard(
        topic: AppearanceTopics.homeWidget,
        glyph: Glyph.overview,
        color: SettingsColors.widget,
        title: AppearanceWords.homeWidget,
        detail: overview.widgetFigures.label,
        onTap: () => _pickWidget(context),
      ),
      SettingCard(
        topic: AppearanceTopics.blocks,
        glyph: Glyph.list,
        color: SettingsColors.sections,
        title: AppearanceWords.blocks,
        detail: AppearanceWords.blocksDetail,
        onTap: () => editOverview(context, overview),
      ),
      SettingCard(
        topic: AppearanceTopics.discount,
        glyph: Glyph.percent,
        color: SettingsColors.brokerDiscount,
        title: BrokerDiscountText.title,
        detail: discountName(_broker.discount),
        onTap: () => _pickDiscount(context),
      ),
      SettingCard(
        topic: AppearanceTopics.minimumFee,
        glyph: Glyph.percent,
        color: SettingsColors.brokerDiscount,
        title: BrokerMinimumText.title,
        detail: BrokerMinimumText.summary(_broker.minimums),
        onTap: () => _pickMinimums(context),
      ),
    ]);
  }
}

/// One of 淺色, 深色, 跟著手機 as a small page drawn in its colours, the
/// chosen one framed and ticked.
class _LookChoice extends StatelessWidget {
  const _LookChoice({
    required this.look,
    required this.chosen,
    required this.onTap,
  });

  final Appearance look;
  final bool chosen;
  final VoidCallback onTap;

  static const _color = SettingsColors.appearance;

  @override
  Widget build(BuildContext context) {
    return ReadAsButton(
      selected: chosen,
      label: look.label,
      onTap: onTap,
      child: GestureDetector(
        onTap: onTap,
        child: Column(
          children: [
            AspectRatio(aspectRatio: 0.9, child: _frame(_picture())),
            const SizedBox(height: Space.s2),
            OneLine(
              look.label,
              alignment: Alignment.center,
              style: TextStyle(
                fontSize: TextSize.body,
                fontWeight: FontWeight.w700,
                color: chosen ? deepOf(_color) : AppColors.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// [picture] in a rounded frame, thick and ticked when chosen, faded
  /// when not.
  Widget _frame(Widget picture) {
    // The frame is drawn over the picture: under it, the picture's
    // corners covered the frame's.
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Radii.large),
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Radii.large),
        border: Border.all(
          color: chosen ? _color : AppColors.line,
          width: chosen ? 3 : 1.5,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // The ones not chosen are faded, so the chosen one stands out.
          Opacity(opacity: chosen ? 1 : 0.5, child: picture),
          if (chosen)
            const Positioned(
              right: 6,
              bottom: 6,
              child: IgnorePointer(
                child: TickSwitch(
                  value: true,
                  color: _color,
                  label: '',
                  onChanged: null,
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// The look as a small page in its theme's colours; 跟著手機 as both
  /// side by side.
  Widget _picture() {
    // Each theme's own paper, surface and line, whichever is showing.
    final light = (
      Color(AppColors.paper.light),
      Color(AppColors.surface.light),
      Color(AppColors.faint.light),
    );
    final dark = (
      Color(AppColors.paper.darkValue),
      Color(AppColors.surface.darkValue),
      Color(AppColors.line.darkValue),
    );
    return switch (look) {
      Appearance.light => _page(light),
      Appearance.dark => _page(dark),
      Appearance.system => Row(
        children: [
          Expanded(child: _page(light)),
          Expanded(child: _page(dark)),
        ],
      ),
    };
  }

  /// A small page in [c]'s paper, surface and line: a bar and a short
  /// line under it.
  static Widget _page((Color, Color, Color) c) => Container(
    color: c.$1,
    padding: const EdgeInsets.all(Space.s2),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: 14,
          decoration: BoxDecoration(
            color: c.$2,
            borderRadius: BorderRadius.circular(Radii.extraSmall),
          ),
        ),
        const SizedBox(height: Space.s2),
        FractionallySizedBox(
          widthFactor: 0.55,
          child: Container(
            height: 6,
            decoration: BoxDecoration(
              color: c.$3,
              borderRadius: BorderRadius.circular(Radii.extraSmall),
            ),
          ),
        ),
      ],
    ),
  );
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
            color: chosen ? color : Colors.transparent,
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
