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
