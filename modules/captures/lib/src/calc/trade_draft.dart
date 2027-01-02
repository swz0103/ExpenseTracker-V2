import 'package:core/time/utc_days.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_entries/model/capture.dart';
import 'package:ledger_entries/rules.dart' show isTradeTold;

import '../model/captures_book.dart';
import '../model/trades_book.dart';
import 'mail_reader.dart';

/// What a trade in shares that waits would be booked as: its [entry], of
/// the stock [code] on [account]; either null until it is known.
final class TradeDraft {
  const TradeDraft({
    required this.capture,
    required this.trade,
    required this.entry,
    required this.account,
    required this.code,
    required this.known,
    required this.twice,
    required this.beyond,
    required this.ticked,
  });

  final Capture capture;
  final CaptureTrade trade;
  final Entry entry;
  final CaptureCard? account;
  final String? code;

  /// Whether the book has it already: written by hand, from a file, in
  /// 過往投資, or from another mail.
  final bool known;

  /// Whether another mail told of it, as where a statement is sent again.
  final bool twice;

  /// Whether it sells more than is held by then.
  final bool beyond;

  /// Whether it is booked with the next press.
  final bool ticked;

  /// Whether it can be booked as it stands, by a tick.
  bool get ready => account != null && code != null && !beyond;
}

typedef _Waiting = ({Capture capture, CaptureTrade trade});

/// The trades that wait in [book], in the order they are booked in: the
/// oldest day first, each day's as its statement has them, but the sales
/// that close a position of that day after what they close.
///
/// Each is on [account] ([TradesBook.lastAccount] unless given), of the
/// stock [codeOf] finds by its name. One is ticked to begin with when
/// nothing is to be looked at first; [byHand] holds what the person ticked
/// or unticked, by the capture's id.
List<TradeDraft> tradesIn(
  CapturesBook book, {
  required String? Function(String name) codeOf,
  String? account,
  Map<String, bool> byHand = const {},
}) {
  final waiting = [
    for (final capture in book.waiting)
      if (capture.trade case final trade?) (capture: capture, trade: trade),
  ]..sort((a, b) => _turnOf(a).compareTo(_turnOf(b)));
  if (waiting.isEmpty) return const [];
  final trades = book.trades;
  final on = account ?? trades.lastAccount;
  final settler = trades.accounts.where((a) => a.id == on).firstOrNull;
  final codes = {
    for (final (:capture, :trade) in waiting)
      capture.id: trade.code ?? codeOf(trade.name),
  };
  final twice = _toldTwice([for (final w in waiting) w.capture], book.done);
  final known = _known(waiting, codes, trades, twice);
  final run = trades.run();
  return [
    for (final (:capture, :trade) in waiting)
      () {
        final entry = _entryOf(capture, trade, settler, codes[capture.id]);
        final ready = settler != null && entry.holding != null;
        final beyond = entry.holding != null && trade.sell && !run.holds(entry);
        final sure =
            !capture.unverified &&
            trade.agrees &&
            !known.contains(capture.id) &&
            !twice.contains(capture.id);
        final ticked = ready && !beyond && (byHand[capture.id] ?? sure);
        if (ticked) run.add(entry);
        return TradeDraft(
          capture: capture,
          trade: trade,
          entry: entry,
          account: settler,
          code: entry.holding,
          known: known.contains(capture.id),
          twice: twice.contains(capture.id),
          beyond: beyond,
          ticked: ticked,
        );
      }(),
  ];
}

/// [drafts], as [tradesIn] gives them, the latest day first.
List<TradeDraft> latestFirst(List<TradeDraft> drafts) {
  final days = <DateTime, List<TradeDraft>>{};
  for (final draft in drafts) {
    (days[draft.entry.date] ??= []).add(draft);
  }
  return [...days.values.toList().reversed.expand((day) => day)];
}

/// When a trade comes among the others, as text that sorts as it does.
String _turnOf(_Waiting waiting) {
  final (:capture, :trade) = waiting;
  final (:mail, :place) = MailReader.placeOf(capture.sources.first);
  final closes = trade.sell && trade.dayTrade ? 1 : 0;
  return '${capture.at.toIso8601String()} $closes $mail '
      '${'$place'.padLeft(6, '0')}';
}

Entry _entryOf(
  Capture capture,
  CaptureTrade trade,
  CaptureCard? settler,
  String? code,
) => Entry(
  id: capture.entryId,
  date: dayOf(capture.at),
  type: trade.sell ? EntryType.sell : EntryType.buy,
  amount: trade.amount,
  price: trade.price,
  account: settler?.id ?? '',
  category: investmentCategory,
  holding: code,
  shares: trade.shares,
  fee: trade.fee,
  tax: trade.tax,
  dayTrade: trade.sell && trade.dayTrade,
);

/// Those of [waiting] another mail tells of too, by id: one waiting here,
/// or one of [done], booked or left out. A statement has every trade of its
/// day, so the second of two alike is the second of the other's: of two
/// mails, only what the one has more of is its own. A mail that may not be
/// the broker's does not stand for one that is.
Set<String> _toldTwice(List<Capture> waiting, List<Capture> done) {
  // How many of each trade each mail has told of so far.
  final sent = <Object, Map<String, int>>{};
  final doubtful = <Object, Map<String, int>>{};
  final twice = <String>{};
  void take(Capture capture, {required bool asked}) {
    final trade = capture.trade;
    if (trade == null) return;
    final key = (capture.at, trade.key);
    final mail = MailReader.placeOf(capture.sources.first).mail;
    final own = (capture.unverified ? doubtful : sent)[key] ??= {};
    final nth = own[mail] = (own[mail] ?? 0) + 1;
    final others = [
      ...?sent[key]?.entries,
      if (capture.unverified) ...?doubtful[key]?.entries,
    ];
    if (asked && others.any((o) => o.key != mail && o.value >= nth)) {
      twice.add(capture.id);
    }
  }

  for (final capture in done) {
    take(capture, asked: false);
  }
  final byMail = [...waiting]
    ..sort((a, b) {
      final first = MailReader.placeOf(a.sources.first);
      final other = MailReader.placeOf(b.sources.first);
      final mails = first.mail.compareTo(other.mail);
      return mails != 0 ? mails : first.place - other.place;
    });
  for (final doubt in [false, true]) {
    for (final capture in byMail) {
      if (capture.unverified == doubt) take(capture, asked: true);
    }
  }
  return twice;
}

/// Those of [waiting] the book has already, by id, each of the stock
/// [codes] says. Each trade of the book stands for one of them, those sure
/// of first; one booked from the same mail is another of its rows, and one
/// told [twice] takes none.
Set<String> _known(
  List<_Waiting> waiting,
  Map<String, String?> codes,
  TradesBook book,
  Set<String> twice,
) {
  final inTurn = [
    for (final again in [false, true])
      for (final doubt in [false, true])
        for (final w in waiting)
          if (twice.contains(w.capture.id) == again &&
              w.capture.unverified == doubt)
            w,
  ];
  final left = <String, List<Entry>>{};
  final known = <String>{};
  for (final (:capture, :trade) in inTurn) {
    final code = codes[capture.id];
    if (code == null) continue;
    final trades = left[code] ??= [...book.tradesOf(code)];
    final mail = MailReader.placeOf(capture.sources.first).mail;
    final own = '${Capture.entryPrefix}${MailReader.idAt(mail, '')}';
    final at = trades.indexWhere(
      (e) =>
          !e.id.startsWith(own) &&
          isTradeTold(
            e,
            sell: trade.sell,
            day: dayOf(capture.at),
            shares: trade.shares,
            amount: trade.amount,
          ),
    );
    if (at < 0) continue;
    known.add(capture.id);
    if (!twice.contains(capture.id)) trades.removeAt(at);
  }
  return known;
}
