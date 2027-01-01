import 'dart:async';

import 'package:domain/investments.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_investments/src/calc/stock_names.dart';
import 'package:ledger_investments/src/feature/stock_picker.dart';

import '../support/fake_investments.dart';
import '../support/past_scope.dart' show tapOn;

/// Choosing a stock by its code or its name.
void main() {
  const held = [
    Holding('0050', '元大台灣50', shares: 1, price: 1, cost: 1, change: 0),
  ];

  /// Opens the picker; what it gives once closed is the list's one item.
  Future<List<String?>> open(
    WidgetTester tester,
    Future<StockNames> names,
  ) async {
    final picked = <String?>[];
    await onScreen(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () async =>
              picked.add(await pickStock(context, names: names, held: held)),
          child: const Text('選'),
        ),
      ),
    );
    await tapOn(tester, '選');
    return picked;
  }

  Future<void> type(WidgetTester tester, String typed) async {
    await tester.enterText(find.byType(TextField), typed);
    await tester.pumpAndSettle();
  }

  final names = StockNames(const {
    '0050': '元大台灣50',
    '00679B': '元大美債20年',
    '2330': '台積電',
  });

  testWidgets('the stocks held until something is typed, then those whose '
      'code or name it is', (tester) async {
    final picked = await open(tester, Future.value(names));
    expect(find.text('元大台灣50'), findsOneWidget);
    expect(find.text('台積電'), findsNothing);
    await type(tester, '臺積');
    expect(find.text('元大台灣50'), findsNothing);
    expect(find.text('台積電'), findsOneWidget);
    await type(tester, '00679b');
    expect(find.text('用代號 00679B'), findsNothing);
    await tapOn(tester, '元大美債20年');
    expect(picked, ['00679B']);
  });

  testWidgets('a code no list has is taken as typed; words of none are not', (
    tester,
  ) async {
    final picked = await open(tester, Future.value(names));
    await type(tester, '沒有這檔');
    expect(find.text('找不到，輸入代號也可以'), findsOneWidget);
    await tester.tap(find.byTooltip('清除搜尋'));
    await tester.pumpAndSettle();
    expect(find.text('元大台灣50'), findsOneWidget);
    await type(tester, '00999b');
    await tapOn(tester, '用代號 00999B');
    expect(picked, ['00999B']);
  });

  testWidgets('closed, it gives none; gone before the names come, nothing '
      'goes wrong', (tester) async {
    final coming = Completer<StockNames>();
    final picked = await open(tester, coming.future);
    await type(tester, '台積');
    expect(find.text('找不到，輸入代號也可以'), findsNothing);
    await tester.tapAt(const Offset(200, 20));
    await tester.pumpAndSettle();
    expect(picked, [null]);
    coming.complete(names);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
