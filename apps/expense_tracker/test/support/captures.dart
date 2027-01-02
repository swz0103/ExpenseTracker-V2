import 'package:expense_tracker/src/core/ledger/models/models.dart';

/// A purchase read from a bank's notice as a test needs it: NT\$75 on
/// 20 December 2026 at 10:24, on the card ending 1234.
Capture captureOf(
  String id, {
  int amount = 75,
  DateTime? at,
  String merchant = '早餐店',
  String? lastFour = '1234',
  String from = 'bank',
  String? kind,
  String? invoice,
  String? text,
  bool unverified = false,
  CaptureState state = CaptureState.waiting,
}) => Capture(
  id: id,
  amount: amount,
  at: at ?? DateTime.utc(2026, 12, 20, 10, 24),
  merchant: merchant,
  lastFour: lastFour,
  kind: kind,
  invoice: invoice,
  text: text,
  unverified: unverified,
  sources: [CaptureSource(id, from)],
  state: state,
);

/// One of the ministry's e-invoices, [number], on [at].
Capture invoiced(
  String id,
  DateTime at, {
  String number = 'AB12345678',
  int amount = 65,
  bool unverified = false,
}) => captureOf(
  id,
  amount: amount,
  at: at,
  lastFour: null,
  from: 'invoiceMail',
  unverified: unverified,
  invoice: '拿鐵 發票 $number',
);

/// A trade a broker's statement tells of: 1,000 shares of 台灣範例 bought
/// at 50.05, for NT\$50,050, on 18 December 2026, paid for on the 22nd.
Capture tradedOf(
  String id, {
  DateTime? on,
  bool sell = false,
  String name = '台灣範例',
  String? code = '9901',
  int shares = 1000,
  double? price = 50.05,
  int amount = 50050,
  int fee = 20,
  int tax = 0,
  bool dayTrade = false,
  bool agrees = true,
  DateTime? settles,
  bool unverified = false,
  CaptureState state = CaptureState.waiting,
}) => Capture.traded(
  id: id,
  at: on ?? DateTime.utc(2026, 12, 18),
  trade: CaptureTrade(
    sell: sell,
    name: name,
    code: code,
    shares: shares,
    price: price,
    amount: amount,
    fee: fee,
    tax: tax,
    dayTrade: dayTrade,
    agrees: agrees,
    settles: settles ?? DateTime.utc(2026, 12, 22),
  ),
  text: '${sell ? '賣出' : '買進'} $name $shares 股',
  unverified: unverified,
  sources: [CaptureSource(id, 'cathayTrades')],
  state: state,
);
