import 'package:expense_tracker/src/core/ledger/models/models.dart';

/// A purchase read from a bank's notice as a test needs it: NT\$75 on
/// 20 December 2026 at 16:53, on the card ending 1234.
Capture captureOf(
  String id, {
  int amount = 75,
  DateTime? at,
  String merchant = '早餐店',
  String? lastFour = '1234',
  String from = 'bank',
  String? kind,
  String? text,
  CaptureState state = CaptureState.waiting,
}) => Capture(
  id: id,
  amount: amount,
  at: at ?? DateTime.utc(2026, 12, 20, 16, 53),
  merchant: merchant,
  lastFour: lastFour,
  kind: kind,
  text: text,
  sources: [CaptureSource(id, from)],
  state: state,
);
