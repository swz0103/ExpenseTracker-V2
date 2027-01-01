import 'dart:io';
import 'dart:typed_data';

import 'package:domain/investments.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_investments/src/calc/statement_files.dart';

import 'fake_investments.dart';
import 'past_scope.dart';
import 'statement_pdf.dart';

/// The button that asks for them.
const statementsButton = '匯入對帳單（PDF、CSV）';

/// What [statementPdf] locks with.
const statementPassword = 'A123456789';

/// Bought, sold, of a stock no list has, and one whose figures differ.
final bought = statementRow(
  '113/03/11',
  '集買',
  '元大台灣50',
  '83',
  '120.50', //
  fee: '14',
  amount: '10,001',
  paid: '10,015(收)',
);
final sold = statementRow(
  '114/08/05',
  '集賣',
  '台積電',
  '100',
  '1,150.00', //
  fee: '163',
  tax: '345',
  amount: '115,000',
  paid: '114,492(付)',
);
final unknown = statementRow(
  '113/05/20',
  '集買',
  '示範精密',
  '500',
  '41.35', //
  fee: '20',
  amount: '20,675',
  paid: '20,695(收)',
);
final differs = statementRow(
  '113/06/03',
  '零買',
  '台積電',
  '10',
  '850.00', //
  fee: '1',
  amount: '8,500',
  paid: '8,601(收)',
);

/// 2330 held, with [files] to choose, read by the module's own reader;
/// none chosen when null.
FakeInvestments statementBook({
  required List<Uint8List>? files,
  List<Entry> entries = const [],
  bool hidden = false,
}) {
  final of = FakeInvestments(
    holdings: const [
      Holding('2330', '台積電', shares: 500, price: 1000, cost: 100000, change: 0),
    ],
    entries: [...entries],
    hidden: hidden,
  );
  final chosen = files == null
      ? null
      : [
          for (final (i, bytes) in files.indexed)
            (name: '對帳單${i + 1}', bytes: bytes),
        ];
  of.past
    ..files = chosen
    ..reads = (given) =>
        readStatements(chosen!, inflate: zlib.decode, password: given);
  return of;
}

/// Opens 過往投資 over [of] and presses [statementsButton].
Future<FakeInvestments> start(WidgetTester tester, FakeInvestments of) async {
  await openPast(tester, of);
  await tapOn(tester, statementsButton);
  return of;
}
