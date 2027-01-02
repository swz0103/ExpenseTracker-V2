import '../../../core/ledger/ledger.dart';
import '../../../core/messages/installment_messages.dart';
import '../../../core/messages/trade_messages.dart';
import '../../../core/widgets/entry_tile.dart' show entryName;

import 'package:design/display/date.dart';
import 'package:design/display/shown.dart';
import 'package:design/words/words.dart';

import 'package:design/words/status_words.dart';
import 'package:ledger_captures/ledger_captures.dart' show CaptureWords;

/// The sign an entry's amount is written with: − for money out, + for
/// money in, none for a transfer.
String entrySign(EntryType type) => switch (type) {
  EntryType.expense || EntryType.buy => '−',
  EntryType.income || EntryType.sell || EntryType.dividend => '+',
  EntryType.transfer => '',
};

/// What an entry looked at is called: both accounts for a transfer, the
/// holding for a trade, what its row calls it otherwise.
String entryTitle(AccountReader accounts, Entry e) => switch (e.type) {
  EntryType.transfer =>
    '${accounts.resolve(e.account).name} → ${accounts.resolve(e.to ?? '').name}',
  EntryType.buy || EntryType.sell || EntryType.dividend => e.holding ?? e.title,
  _ => entryName(e),
};

/// Each thing written with [e], as (what it is, what was written), in the
/// order an entry looked at shows them; what was left empty is left out,
/// and a note that only repeats [title] too. An entry dated after
/// [today] has its day marked 預定. Every amount and number of
/// shares is written as [shown] writes it: dots while 隱藏金額 is on, as
/// the amount on the card above. [heardFrom] is where it was
/// read from, for one booked from 通知匣.
List<(String, String)> entryDetails(
  AccountReader accounts,
  Entry e,
  String title, {
  required DateTime today,
  required Shown shown,
  Iterable<String> heardFrom = const [],
}) {
  final account = accounts.resolve(e.account);
  return [
    if (e.type != EntryType.transfer) (Words.account, account.name),
    (
      Words.date,
      isPlanned(e, today)
          ? '${formatMMMEd(e.date)} · ${StatusWords.planned}'
          : formatMMMEd(e.date),
    ),
    // One that is the title is not said twice.
    if (e.merchant.isNotEmpty && e.merchant != title)
      (Words.merchant, e.merchant),
    if (e.tags.isNotEmpty) (Words.tag, e.tags.map((t) => '#$t').join(' ')),
    if (e.parts.isNotEmpty)
      (
        '拆分',
        [for (final (name, v) in e.parts) '$name ${shown.money(v)}'].join('、'),
      ),
    if (e.installments > 1)
      ('分期', installmentPlan(e.amount, e.installments, money: shown.money)),
    if (e.shares != 0) ('股數', '${shown.shares(e.shares.abs())} 股'),
    if (e.fee > 0) (Words.fee, shown.money(e.fee)),
    if (e.tax > 0)
      (e.type == EntryType.dividend ? '二代健保' : '稅', shown.money(e.tax)),
    if (e.dayTrade) (TradeWords.soldAs, TradeWords.dayTrade),
    if (e.home case final home?) (Words.homeWorth, shown.money(home)),
    if ((e.type, e.received) case (EntryType.transfer, final received?))
      ('轉入金額', shown.moneyIn(received, accounts.resolve(e.to ?? '').currency)),
    if (heardFrom.isNotEmpty) (CaptureWords.from, heardFrom.join('、')),
    if (e.note.isNotEmpty && e.note != title) (Words.note, e.note),
  ];
}

/// The details of an entry looked at, put where its view shows them:
/// account, day, merchant and tags as chips on its card, the note beside
/// the receipt, and the rest as cells under them.
typedef EntryParts = ({
  List<(String, String)> chips,
  String? note,
  List<(String, String)> cells,
});

/// [details], from [entryDetails], put where an entry looked at shows
/// them, each part in the same order.
EntryParts entryParts(List<(String, String)> details) {
  String? note;
  final chips = <(String, String)>[];
  final cells = <(String, String)>[];
  for (final detail in details) {
    switch (detail.$1) {
      case Words.note:
        note = detail.$2;
      case Words.account || Words.date || Words.merchant || Words.tag:
        chips.add(detail);
      default:
        cells.add(detail);
    }
  }
  return (chips: chips, note: note, cells: cells);
}
