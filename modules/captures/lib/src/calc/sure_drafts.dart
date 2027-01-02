import 'package:core/time/utc_days.dart';
import 'package:ledger_entries/model/capture.dart';

import '../model/captures_book.dart';
import 'capture_draft.dart';
import 'mail_reader.dart';

/// Of what waits in [book], those of the captures [heard] that leave
/// nothing to ask, to be booked by themselves (刷卡自動入帳): on a card
/// the book knows, at a shop money was spent at before, so under the
/// category given it then, and in the book in no other way: neither
/// written by hand, nor told of from elsewhere, in the days about it, nor
/// taken by something repeating. Any other waits for the person, as all do
/// with that turned off; a trade in shares always, as it is none of
/// [draftsOf]; an e-invoice always, as it never says what paid,
/// a line of a bill, as nothing told of it on the day, and one told of in a
/// mail that may not be the bank's.
List<CaptureDraft> sureOf(CapturesBook book, Set<String> heard) => [
  for (final draft in draftsOf(book))
    if (heard.contains(draft.capture.id) &&
        draft.ready &&
        !draft.capture.unverified &&
        MailReader.of(draft.capture) != MailReader.cathayBill &&
        draft.capture.invoice == null &&
        book.knows(draft.entry.merchant) &&
        !book.repeats(draft.entry.amount, draft.entry.account) &&
        !_written(book, draft.capture) &&
        !_toldElsewhere(book, draft.capture))
      draft,
];

/// How many days before and after a purchase another like it may be dated
/// and still be it: a bank's day is not always the person's.
const _near = 3;

/// Whether an entry not of a capture may be [capture].
bool _written(CapturesBook book, Capture capture) {
  final cards = book.cards;
  final day = dayOf(capture.at);
  return [for (var i = -_near; i <= _near; i++) i]
      .expand((days) => book.spentOn(day.add(Duration(days: days))))
      .any(
        (e) =>
            !e.id.startsWith(Capture.entryPrefix) &&
            e.amount == capture.amount &&
            mayBeOn(e.account, capture, cards),
      );
}

/// Whether one like [capture] was heard of through other readers only, too
/// far apart in time to be taken for the same (`Capture.sameAs`).
bool _toldElsewhere(CapturesBook book, Capture capture) {
  final day = dayOf(capture.at);
  final cards = digitsOf(book.cards);
  return [...book.waiting, ...book.done].any(
    (c) =>
        c.id != capture.id &&
        c.amount == capture.amount &&
        cards.mayBeOne(c.lastFour, capture.lastFour) &&
        dayOf(c.at).difference(day).inDays.abs() <= _near &&
        !c.sharesReader(capture),
  );
}
