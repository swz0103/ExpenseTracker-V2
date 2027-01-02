import 'package:flutter/foundation.dart';
import 'package:ledger_captures/ledger_captures.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_entries/model/capture.dart';

/// The day the tests are on: a Monday.
final today = DateTime.utc(2026, 12, 21);

/// NT\$75 on 20 December 2026 at 10:24, on the card ending 1234.
Capture captureOf(
  String id, {
  int amount = 75,
  DateTime? at,
  String merchant = '早餐店',
  String? lastFour = '1234',
  String? kind,
  String? invoice,
  String? text,
  String from = 'cathay',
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
  sources: [CaptureSource(id, from)],
  unverified: unverified,
  state: state,
);

/// NT\$75 at 早餐店 on 20 December 2026, by its e-invoice.
Capture invoiced(
  String id, {
  int amount = 75,
  int day = 20,
  CaptureState state = CaptureState.waiting,
}) => captureOf(
  id,
  amount: amount,
  at: DateTime.utc(2026, 12, day),
  lastFour: null,
  invoice: '拿鐵 發票 AB12345678',
  from: 'invoiceMail',
  state: state,
);

/// An entry written by hand on [day] December 2026.
Entry written(
  String id, {
  int amount = 75,
  String account = 'cash',
  int day = 20,
}) => Entry(
  id: id,
  date: DateTime.utc(2026, 12, day),
  type: EntryType.expense,
  amount: amount,
  account: account,
  category: '飲食',
);

/// A book of purchases and [entries] that books, leaves out and takes back
/// as the app's does, and tells of each change.
final class FakeBook extends ChangeNotifier implements CapturesBook {
  FakeBook([Iterable<Capture> captures = const [], this.entries = const []])
    : _captures = {for (final c in captures) c.id: c};

  final Map<String, Capture> _captures;
  List<Entry> entries;

  @override
  List<CaptureCard> cards = const [
    CaptureCard(id: 'cube', name: '日常卡', fours: ['1234']),
    CaptureCard(id: 'other', name: '另一張卡'),
  ];

  @override
  List<CaptureCard> get payers => [
    const CaptureCard(id: 'cash', name: '現金'),
    ...cards,
  ];

  @override
  String? lastPayer;

  @override
  late final FakeTrades trades = FakeTrades(this);

  CaptureState stateOf(String id) => _captures[id]!.state;

  List<Capture> _of(bool Function(CaptureState state) of) => [
    for (final c in _captures.values)
      if (of(c.state)) c,
  ]..sort((a, b) => b.at.compareTo(a.at));

  @override
  List<Capture> get waiting => _of((s) => s == CaptureState.waiting);

  @override
  List<Capture> get done => _of((s) => s != CaptureState.waiting);

  @override
  DateTime get today => DateTime.utc(2026, 12, 21);

  @override
  List<Entry> spentOn(DateTime day) => [
    for (final e in entries)
      if (e.date == day) e,
  ];

  @override
  Entry? entryOf(Capture capture) =>
      entries.where((e) => e.id == capture.entryId).firstOrNull;

  @override
  Entry? lastBookedAt(String told) => [
    for (final c in done)
      if (c.merchant == told) ?entryOf(c),
  ].firstOrNull;

  @override
  String categoryFor(String shop, {String kind = ''}) =>
      shop == '早餐店' || kind.startsWith('餐') ? '飲食' : '其他支出';

  @override
  bool knows(String shop) => shop == '早餐店';

  /// What something repeating takes, and from which card.
  (int, String)? repeating;

  @override
  bool repeats(int amount, String card) => repeating == (amount, card);

  VoidCallback? _move(Iterable<String> ids, CaptureState state) {
    final before = {for (final id in ids) id: _captures[id]!};
    if (before.isEmpty) return null;
    before.forEach((id, c) => _captures[id] = c.inState(state));
    notifyListeners();
    return () {
      _captures.addAll(before);
      notifyListeners();
    };
  }

  @override
  VoidCallback book(List<Entry> added) {
    final before = entries;
    entries = [...entries, ...added];
    final back = _move([
      for (final e in added) e.id.substring(Capture.entryPrefix.length),
    ], CaptureState.booked);
    return () {
      entries = before;
      back?.call();
    };
  }

  @override
  VoidCallback? ignore(Iterable<String> ids) =>
      _move(ids.toList(), CaptureState.ignored);

  @override
  bool canPutBack(String id) => entryOf(_captures[id]!) == null;

  @override
  VoidCallback? putBack(String id) => _move([id], CaptureState.waiting);

  @override
  VoidCallback? endsIn(String card, String digits) {
    final before = cards;
    cards = [
      for (final c in cards)
        c.id == card
            ? CaptureCard(id: c.id, name: c.name, fours: [...c.fours, digits])
            : c,
    ];
    notifyListeners();
    return () {
      cards = before;
      notifyListeners();
    };
  }
}

/// What a [FakeBook] has of trades in shares: the [written] ones, and as
/// many shares of each stock as they leave.
final class FakeTrades implements TradesBook {
  FakeTrades(this._book);

  final FakeBook _book;

  @override
  List<CaptureCard> accounts = const [
    CaptureCard(id: 'bank', name: '交割戶'),
    CaptureCard(id: 'cash', name: '現金'),
  ];

  @override
  String? lastAccount = 'bank';

  /// The codes of names the book knows, and those the exchanges list.
  Map<String, String> codes = const {'台灣範例': '9901'};
  Map<String, String> lists = const {};

  /// What [listed] was asked, in turn.
  final asked = <Set<String>>[];

  /// The book's trades, those booked from here among them.
  List<Entry> get written => [
    for (final e in _book.entries)
      if (e.holding != null) e,
  ];

  @override
  String? codeOf(String name) => codes[name];

  @override
  Future<Map<String, String>> listed(Set<String> names) async {
    asked.add(names);
    return {for (final name in names) name: ?lists[name]};
  }

  @override
  List<Entry> tradesOf(String code) => [
    for (final e in written)
      if (e.holding == code) e,
  ];

  @override
  SharesRun run() => _FakeRun([...written]);
}

final class _FakeRun implements SharesRun {
  _FakeRun(this._trades);

  final List<Entry> _trades;

  @override
  bool holds(Entry trade) {
    var held = 0;
    for (final e in _trades) {
      if (e.holding != trade.holding || e.date.isAfter(trade.date)) continue;
      held += e.type == EntryType.sell ? -e.shares : e.shares;
    }
    return trade.type != EntryType.sell || trade.shares <= held;
  }

  @override
  void add(Entry trade) => _trades.add(trade);
}

/// 1,000 shares of 台灣範例 bought at 50.05 on 18 December 2026, settled on
/// the 22nd, in the mail [id] begins with.
Capture tradedOf(
  String id, {
  int day = 18,
  bool sell = false,
  String name = '台灣範例',
  String? code,
  int shares = 1000,
  double? price = 50.05,
  int amount = 50050,
  int fee = 20,
  int tax = 0,
  bool dayTrade = false,
  bool agrees = true,
  bool unverified = false,
  CaptureState state = CaptureState.waiting,
}) => Capture.traded(
  id: id,
  at: DateTime.utc(2026, 12, day),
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
    settles: DateTime.utc(2026, 12, day + 4),
  ),
  text: CaptureWords.tradeText(name, shares, amount, sell: sell),
  unverified: unverified,
  sources: [CaptureSource(id, 'cathayTrades')],
  state: state,
);

/// A trade of 9901 the book has, [shares] for [amount] on [day] December
/// 2026.
Entry tradeWritten(
  String id, {
  EntryType type = EntryType.buy,
  int day = 18,
  int shares = 1000,
  int amount = 50050,
  String holding = '9901',
  String account = 'bank',
}) => Entry(
  id: id,
  date: DateTime.utc(2026, 12, day),
  type: type,
  amount: amount,
  account: account,
  category: investmentCategory,
  holding: holding,
  shares: shares,
);

/// A phone that can be asked, and how often its settings were opened.
final class FakeAccess extends ChangeNotifier implements NoticeAccess {
  FakeAccess({this.offered = true, this._on = false});

  @override
  final bool offered;
  bool _on;
  var opened = 0;

  @override
  bool get on => _on;
  set on(bool value) {
    _on = value;
    notifyListeners();
  }

  @override
  Future<void> openSettings() async => opened++;
}

/// 刷卡自動入帳, turned on and off.
final class FakeSelfBooking extends ChangeNotifier implements SelfBooking {
  var _on = false;

  @override
  bool get on => _on;

  @override
  void turn({required bool on}) {
    _on = on;
    notifyListeners();
  }
}

/// A Gmail that answers [connect] with [answers], a problem, or, with
/// none, is on from then; and what was [asked] of it, in turn.
final class FakeMail extends ChangeNotifier implements MailAccess {
  FakeMail({this.offered = true, this._on = false});

  @override
  final bool offered;
  bool _on;
  bool _busy = false;
  String? _problem;
  String? answers;
  final asked = <String>[];

  @override
  bool stuck = false;

  @override
  bool get on => _on;

  @override
  bool get busy => _busy;
  set busy(bool value) {
    _busy = value;
    notifyListeners();
  }

  @override
  String? get problem => _problem;
  set problem(String? value) {
    _problem = value;
    notifyListeners();
  }

  @override
  Future<void> connect() async {
    asked.add('connect');
    _on = answers == null || _on;
    problem = answers;
  }

  @override
  MailLock bill = MailLock.shut;

  @override
  BillFound? billFound;

  /// The password that opens the bill.
  static const opensBill = 'A123456789';

  @override
  Future<void> openBills(String? password) async {
    asked.add('openBills $password');
    bill = switch (password) {
      null => MailLock.shut,
      opensBill => MailLock.open,
      _ => MailLock.wrong,
    };
    notifyListeners();
  }

  @override
  bool tradesOn = false;

  @override
  MailLock trades = MailLock.shut;

  @override
  int? tradesFound;

  /// The password that opens the broker's statements.
  static const opensTrades = 'C123456789';

  @override
  Future<void> openTrades(String? password) async {
    asked.add('openTrades $password');
    tradesOn = password != null;
    trades = switch (password) {
      null => MailLock.shut,
      opensTrades => MailLock.open,
      _ => MailLock.wrong,
    };
    notifyListeners();
  }

  @override
  Future<void> openTradesAsBills() async {
    asked.add('openTradesAsBills');
    tradesOn = true;
    trades = MailLock.open;
    notifyListeners();
  }

  @override
  Future<void> disconnect() async {
    asked.add('disconnect');
    _on = false;
    notifyListeners();
  }
}
