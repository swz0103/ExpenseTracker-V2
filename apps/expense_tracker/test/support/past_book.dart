import 'dart:convert';
import 'dart:io' show zlib;
import 'dart:typed_data';

import 'package:domain/testing.dart';
import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/app/ledger_past_trades.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/backup/model/backup_manager.dart';
import 'package:flutter/widgets.dart' show Scrollable;
import 'package:flutter_test/flutter_test.dart';

import 'place.dart';
import 'places.dart' show go, show;

/// The demo ledger with 過往投資: a stock bought twice before its split and
/// once since, sold in part; one bought on a day not remembered; and one
/// only 過往投資 holds.
Ledger pastLedger() {
  final ledger = demoLedger();
  final past = LedgerPastTrades(ledger);
  Entry trade(
    EntryType type,
    String code,
    int shares,
    int amount,
    DateTime? day, {
    int fee = 0,
    int tax = 0,
  }) => Entry(
    id: past.newId(),
    date: day ?? past.undatedDayOf(code),
    type: type,
    amount: amount,
    account: pastInvestmentsId,
    category: investmentCategory,
    holding: code,
    shares: shares,
    fee: fee,
    tax: tax,
    mark: day == null ? EntryMark.undated : null,
  );
  past
    ..keep([
      trade(EntryType.buy, '0050', 200, 27640, DateTime.utc(2023, 5, 10)),
      trade(EntryType.buy, '0050', 100, 18850, DateTime.utc(2024, 9, 2)),
      trade(EntryType.buy, '0050', 1000, 49200, DateTime.utc(2025, 7, 8)),
      trade(
        EntryType.sell,
        '0050',
        500,
        28100,
        DateTime.utc(2025, 12, 1),
        fee: 40,
        tax: 28,
      ),
    ])
    ..keep([trade(EntryType.buy, '00878', 3000, 56400, null)])
    ..keep([
      trade(EntryType.buy, '1101', 2000, 74600, DateTime.utc(2022, 3, 7)),
    ]);
  return ledger;
}

/// A broker's statement of made-up trades as a CSV: two of stocks the demo
/// knows, one it does not, and one whose figures do not agree.
final pastStatement = utf8.encode(
  '成交日期,買賣別,股票名稱,股數,單價,手續費,交易稅,價金,淨收付金額\n'
  '2024/01/15,現買,元大高股息,1000,35.20,20,0,35200,-35220\n'
  '2024/02/06,現買,台積電,65,640.00,24,0,41600,-41624\n'
  '2024/03/11,現買,示範精密,500,41.35,20,0,20675,-20695\n'
  '2024/05/20,現賣,元大高股息,1000,38.90,20,38,38900,38742\n',
);

/// A statement no reader opens without its password.
final lockedStatement = writtenPdf(
  const [
    [(30, 560, '對帳單', 30)],
  ],
  pack: zlib.encode,
  password: 'A123456789',
);

/// A [BackupManager] that gives [files] when statements are chosen.
final class PastFiles extends Fake implements BackupManager {
  PastFiles(this.files);

  final List<Uint8List> files;

  @override
  bool get hasPassword => false;

  @override
  Future<List<({String name, Uint8List bytes})>?> readFiles() async => [
    for (final (i, bytes) in files.indexed)
      (name: '對帳單 ${i + 1}.pdf', bytes: bytes),
  ];
}

const _past = ['更多', '投資與股息', '~過往投資'];

/// 過往投資 on [pastLedger].
const pastPaths = <(String, List<String>)>[
  ('過往投資', _past),
  ('過往投資 展開', [..._past, '元大台灣50']),
  ('過往投資 加一筆', [..._past, '加一筆']),
  ('過往投資 選股票', [..._past, '加一筆', '股票']),
  ('過往投資 改一筆', [..._past, '元大台灣50', '賣出 500 股']),
  ('一檔持股 有過往', ['更多', '投資與股息', '台灣50']),
];

/// What importing a statement shows: its trades to tick, and the sheet
/// that asks for the password of a locked one. The files are read on
/// another isolate, which is waited for.
final pastImports = <Place>[
  for (final (name, file, until) in [
    ('過往投資 匯入', pastStatement, '加入 2 筆'),
    ('過往投資 對帳單密碼', lockedStatement, '對帳單有密碼'),
  ])
    Place(name, (tester, look) async {
      await show(
        tester,
        look.width,
        look.text,
        height: look.height,
        still: look.still,
        scaler: look.scaler,
        book: pastLedger(),
        keys: PastFiles([file]),
      );
      await openImport(tester, until);
    }),
];

/// Presses 匯入對帳單 and waits for [until] to be on the screen.
Future<void> openImport(WidgetTester tester, String until) async {
  await go(tester, _past, scroll: true);
  final button = find.text('匯入對帳單（PDF、CSV）');
  await tester.scrollUntilVisible(
    button,
    200,
    scrollable: find.byType(Scrollable).last,
  );
  await tester.tap(button);
  final waited = Stopwatch()..start();
  while (find.text(until).evaluate().isEmpty &&
      waited.elapsed < const Duration(seconds: 5)) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
  expect(find.text(until), findsOneWidget);
}
