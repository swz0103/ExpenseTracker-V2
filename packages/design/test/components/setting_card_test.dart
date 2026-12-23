import 'package:design/components.dart';
import 'package:design/glyphs.dart';
import 'package:design/setting_topic.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The settings' cards: one grey under them all, the colour on the icon.
void main() {
  Future<void> show(
    WidgetTester tester,
    Widget card, {
    double width = 320,
    double text = 1,
  }) => tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(text)),
        child: child!,
      ),
      home: Scaffold(
        body: Center(
          child: SizedBox(width: width, child: card),
        ),
      ),
    ),
  );

  Color tileOf(WidgetTester tester) =>
      (tester
                  .widget<Container>(
                    find.descendant(
                      of: find.byType(TintedIcon),
                      matching: find.byType(Container),
                    ),
                  )
                  .decoration!
              as BoxDecoration)
          .color!;

  Widget setting({bool? value, ValueChanged<bool>? onChanged}) => SettingCard(
    topic: const SettingTopic('震動'),
    glyph: Glyph.vibrate,
    color: Palette.orange,
    title: '震動',
    detail: '標準',
    value: value,
    onChanged: onChanged,
    onTap: () {},
  );

  testWidgets('a card has its icon at the left, its name over its state, and '
      'the switch at the right, on the grey', (tester) async {
    await show(tester, setting(value: true, onChanged: (_) {}));
    final icon = tester.getRect(find.byType(TintedIcon));
    final name = tester.getRect(find.text('震動'));
    final state = tester.getRect(find.text('標準'));
    final tick = tester.getRect(find.byType(TickSwitch));
    expect(icon.right, lessThan(name.left));
    expect(name.bottom, lessThanOrEqualTo(state.top));
    expect(state.right, lessThan(tick.left));
    expect(tick.height, greaterThanOrEqualTo(48));
    final ground = tester.widget<Material>(
      find
          .descendant(
            of: find.byType(ColorCard),
            matching: find.byType(Material),
          )
          .first,
    );
    expect(ground.color, AppColors.surface);
    expect(tileOf(tester), tintOf(Palette.orange, 0.3));
  });

  testWidgets('switched off, the icon loses its colour; the switch turns it '
      'back on', (tester) async {
    bool? turned;
    await show(tester, setting(value: false, onChanged: (on) => turned = on));
    expect(tileOf(tester), tintOf(AppColors.faint, 0.3));
    await tester.tap(find.byType(TickSwitch));
    expect(turned, isTrue);
  });

  testWidgets('a state of a few words stays on one line; a sentence wraps '
      'and is read whole', (tester) async {
    Future<double> height(String detail) async {
      await show(
        tester,
        AcrossCard(
          glyph: Glyph.lock,
          color: Palette.slate,
          title: '名稱',
          detail: detail,
        ),
        width: 240,
      );
      return tester.getSize(find.text(detail)).height;
    }

    final one = await height('回到畫面');
    expect(await height('一二三四五六七八九十一二'), closeTo(one, 1));
    expect(await height('密碼或救援碼外流時，舊的都會失效，要再設一次'), greaterThan(one * 1.5));
  });

  testWidgets('one with only a name is 48 dp to press', (tester) async {
    for (final half in [false, true]) {
      await show(
        tester,
        AcrossCard(
          glyph: Glyph.safe,
          color: Palette.orange,
          title: '還原',
          half: half,
          onTap: () {},
        ),
      );
      expect(tester.getSize(find.byType(AcrossCard)).height, 48);
    }
  });

  testWidgets('two fit a row while no name shrinks by over a tenth', (
    tester,
  ) async {
    Future<bool> fit(double width, {double text = 1}) async {
      late bool fits;
      await show(
        tester,
        Builder(
          builder: (context) {
            fits = AcrossCard.twoFit(context, width, const [
              ('外觀與操作', '跟著手機'),
              ('關於', '0.24.0'),
            ], gap: 10);
            return const SizedBox();
          },
        ),
        text: text,
      );
      return fits;
    }

    expect(await fit(320), isTrue);
    expect(await fit(320, text: 1.8), isFalse);
    expect(await fit(200), isFalse);
  });

  for (final (look, dark, high) in const [
    ('light', false, false),
    ('dark', true, false),
    ('high contrast', false, true),
    ('dark, high contrast', true, true),
  ]) {
    test('$look: the words read at 4.5:1 on the grey, and every icon at 3:1 '
        'on its tint', () {
      Shade.dark = dark;
      Shade.contrast = high;
      addTearDown(() {
        Shade.dark = false;
        Shade.contrast = false;
      });
      for (final style in [AcrossCard.titleStyle, AcrossCard.detailStyle]) {
        expect(
          contrastOf(style.color!, AppColors.surface),
          greaterThanOrEqualTo(4.5),
        );
      }
      for (final MapEntry(key: name, value: color) in {
        ...Palette.all,
        'off': AppColors.faint,
        'main': AppColors.accent,
      }.entries) {
        expect(
          contrastOf(deepOf(color), tintOf(color, 0.3)),
          greaterThanOrEqualTo(3),
          reason: name,
        );
      }
    });
  }
}
