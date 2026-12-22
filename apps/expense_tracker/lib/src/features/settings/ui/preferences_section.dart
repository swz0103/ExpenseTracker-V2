import 'package:flutter/material.dart';

import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';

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
    required this.overviewCards,
    required this.book,
    required this.setBroker,
    required this.bookChanges,
  });

  final Preferences preferences;

  /// 總覽's cards: what the home-screen widget shows and the blocks,
  /// drawn by 總覽 and handed in by `app/` (rule A2, review 138 R138-4).
  final List<Widget> overviewCards;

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
        builder: (context, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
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
            const SizedBox(height: Space.s3),
            _HighContrast(preferences),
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
    return CardGrid(
      [
        SettingCard(
          topic: AppearanceTopics.look,
          glyph: Glyph.moon,
          color: SettingsColors.appearance,
          title: AppearanceWords.look,
          detail: preferences.highContrast
              ? '${preferences.appearance.label} · ${AppearanceWords.highContrast}'
              : preferences.appearance.label,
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
        ...overviewCards,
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
      ],
      columns: 1,
      gap: 10,
    );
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

/// 高對比, on or off, under the three looks: deeper grey words and
/// clearer lines, light or dark (2026-12-20).
class _HighContrast extends StatelessWidget {
  const _HighContrast(this.preferences);

  final Preferences preferences;

  @override
  Widget build(BuildContext context) {
    final on = preferences.highContrast;
    void change(bool value) => preferences.update(highContrast: value);
    return ToggleRow(
      key: const ValueKey('look:high-contrast'),
      value: on,
      onChanged: change,
      label: AppearanceWords.highContrast,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.s2),
        child: Row(
          children: [
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppearanceWords.highContrast,
                    style: TextStyle(
                      fontSize: TextSize.body,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(AppearanceWords.highContrastDetail, style: mutedSmall),
                ],
              ),
            ),
            ExcludeSemantics(
              child: TickSwitch(
                value: on,
                onChanged: change,
                label: AppearanceWords.highContrast,
                color: SettingsColors.appearance,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
