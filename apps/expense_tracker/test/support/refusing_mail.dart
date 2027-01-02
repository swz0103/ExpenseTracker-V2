import 'package:flutter/foundation.dart';
import 'package:ledger_captures/ledger_captures.dart';

/// A Gmail already on, in which no password typed opens anything: what the
/// preview's own never is ([MailLock.wrong]). The bills open from the start
/// with `billsOpen`, so their password is offered for the broker's statements.
final class RefusingMail extends ChangeNotifier implements MailAccess {
  RefusingMail({bool billsOpen = false})
    : _bill = billsOpen ? MailLock.open : MailLock.shut;

  MailLock _bill;
  var _trades = MailLock.shut;

  @override
  bool get offered => true;

  @override
  bool get on => true;

  @override
  bool get busy => false;

  @override
  String? get problem => null;

  @override
  bool get stuck => false;

  @override
  MailLock get bill => _bill;

  @override
  BillFound? get billFound => null;

  @override
  bool get tradesOn => _trades != MailLock.shut;

  @override
  MailLock get trades => _trades;

  @override
  int? get tradesFound => null;

  static MailLock _tried(String? password) =>
      password == null ? MailLock.shut : MailLock.wrong;

  @override
  Future<void> openBills(String? password) async {
    _bill = _tried(password);
    notifyListeners();
  }

  @override
  Future<void> openTrades(String? password) async {
    _trades = _tried(password);
    notifyListeners();
  }

  @override
  Future<void> openTradesAsBills() => openTrades('');

  @override
  Future<void> connect() async {}

  @override
  Future<void> disconnect() async {}
}
