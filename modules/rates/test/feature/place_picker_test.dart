import 'package:design/places/flag_mark.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_rates/ledger_rates.dart';
import 'package:ledger_rates/src/feature/place_picker.dart';

import '../support/screen.dart';

void main() {
  Future<List<List<String>>> open(
    WidgetTester tester, {
    List<String> shown = const ['JPY', 'USD'],
    double scale = 1,
  }) async {
    final told = <List<String>>[];
    await onScreen(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () =>
              pickPlaces(context, shown: shown, onChanged: told.add),
          child: const Text('打開'),
        ),
      ),
      scale: scale,
    );
    await tester.tap(find.text('打開'));
    await tester.pumpAndSettle();
    return told;
  }

  bool picked(WidgetTester tester, String label) =>
      tester
          .getSemantics(find.bySemanticsLabel(label))
          .getSemanticsData()
          .flagsCollection
          .isSelected
          .toBoolOrNull() ??
      false;

  testWidgets('every place is there under its continent, those shown '
      'filled', (tester) async {
    await open(tester);
    expect(find.byType(FlagMark), findsNWidgets(RatePlaces.all.length));
    for (final group in const ['亞洲', '歐洲', '美洲與大洋洲']) {
      expect(find.text(group), findsOneWidget);
    }
    expect(picked(tester, '日本，日圓'), isTrue);
    expect(picked(tester, '韓國，韓圓'), isFalse);
  });

  testWidgets('a tap shows one after the others, another hides it, and the '
      'last stays', (tester) async {
    final told = await open(tester);
    await tester.tap(find.text('韓國'));
    await tester.pump();
    expect(picked(tester, '韓國，韓圓'), isTrue);
    await tester.tap(find.text('日本'));
    await tester.pump();
    await tester.tap(find.text('美國'));
    await tester.pump();
    await tester.tap(find.text('韓國'));
    await tester.pump();
    expect(told, [
      ['JPY', 'USD', 'KRW'],
      ['USD', 'KRW'],
      ['KRW'],
    ]);
    expect(picked(tester, '韓國，韓圓'), isTrue);
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();
    expect(find.text('選國家'), findsNothing);
  });

  testWidgets('one is found by its country, its currency or its code', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.byTooltip('找國家'));
    await tester.pump();
    Future<void> type(String words) async {
      await tester.enterText(find.byType(TextField), words);
      await tester.pump();
    }

    await type('克朗');
    expect(find.byType(FlagMark), findsNWidgets(4));
    expect(find.text('亞洲'), findsNothing);
    await type('chf');
    expect(find.text('瑞士'), findsOneWidget);
    expect(find.byType(FlagMark), findsOneWidget);
    await type('火星');
    expect(find.text('沒有叫「火星」的國家'), findsOneWidget);
    // Cleared, all are there again, under the name of the sheet.
    await tester.tap(find.byTooltip('清除搜尋'));
    await tester.pump();
    expect(find.text('選國家'), findsOneWidget);
    expect(find.byType(FlagMark), findsNWidgets(RatePlaces.all.length));
  });

  testWidgets('with large text two are beside each other', (tester) async {
    await open(tester, scale: 2);
    double top(String country) => tester.getTopLeft(find.text(country)).dy;
    expect(top('日本'), top('韓國'));
    expect(top('中國'), greaterThan(top('日本')));
    expect(tester.takeException(), isNull);
  });
}
