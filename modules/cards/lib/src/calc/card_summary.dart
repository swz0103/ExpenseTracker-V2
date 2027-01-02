import 'package:core/foundation_values.dart'
    show BusinessDate, BusinessDayAnswer;
import 'package:core/percent/percent.dart' show percent;
import 'package:design/words/words.dart';
import 'package:domain/credit_cards.dart' show CardBillStatus;
import 'package:ledger_accounts/billing.dart';
import 'package:ledger_accounts/model.dart' show Account;
import 'package:ledger_entries/model.dart';

import '../model/card_book.dart';
import '../model/words.dart';

/// What a card's page shows, worked out from the book: the last statement
/// and what is still owed on it, what has been spent since, the credit
/// left, the purchases paid in instalments, cashback and fees this year,
/// and the entries its buttons start. The words are the page's; every sum
/// and every day is here, so it can be checked without a screen.
final class CardSummary {
  /// [card] as the book holds it [today].
  CardSummary.of(this.card, {required this._book, required this.today});

  final CardBook _book;
  final Account card;
  final DateTime today;

  /// The last statement closed: its first and last day, and when it must
  /// be paid.
  late final (DateTime, DateTime, DateTime) statement = _book.statement(card);
  DateTime get start => statement.$1;
  DateTime get end => statement.$2;
  DateTime get due => statement.$3;

  /// What is still to pay on the last statement.
  late final int owed = _book.statementDue(card);

  /// Where the last statement stands today: paid, due or overdue.
  late final CardBillStatus billStatus = _book.billStatus(card);

  /// Purchases since the statement closed, and refunds against them.
  late final List<Entry> unbilled = _book.unbilled(card);

  /// [unbilled] by the day, in its order.
  late final List<(DateTime, List<Entry>)> unbilledByDay = () {
    final days = <DateTime, List<Entry>>{};
    for (final e in unbilled) {
      (days[e.date] ??= []).add(e);
    }
    return [for (final MapEntry(:key, :value) in days.entries) (key, value)];
  }();

  /// What was owed when the card was added that the statement did not
  /// bill, on no entry of its own.
  late final int openedWith = _book.openedSince(card);

  /// What [unbilled] comes to beside [openedWith].
  late final int spentSince = _book.spentSince(card);

  /// What was paid beyond what the last statement asked, taken off the
  /// next.
  late final int overpaid = _book.overpaid(card);

  /// What the next statement asks so far: [spentSince] and [instalments],
  /// less [overpaid].
  late final int notBilled = _book.notBilled(card);

  /// What the next statement bills of the purchases in instalments.
  int get instalments => notBilled - spentSince + overpaid;

  /// Whether nothing is left to pay on the last statement: the page then
  /// leads with the one under way, as what is asked next.
  bool get settled => owed == 0;

  /// Purchases still being paid in instalments.
  late final List<Entry> plans = _book.instalmentsOn(card);

  /// How many instalments of [e] have been billed by the end of today:
  /// the same moment [unbilledOf] is read at, so on a closing day 第 n 期
  /// and 剩 agree.
  int periodsBilled(Entry e) => _book.billedPeriods(e, today);

  /// What the next statement bills of [e], refunds by today having
  /// cancelled what they did: the periods to come add up to [unbilledOf].
  int nextBilled(Entry e) => _book.nextBilled(e);

  /// What is left to be billed of [e] after today, as [debt] is read at
  /// the end of today: an instalment billed today is owed, not still to
  /// bill, so the credit taken is counted once on a closing day;
  /// what refunds cancelled is billed.
  int unbilledOf(Entry e) => _book.stillToBill(e);

  /// What the instalment purchases have left to bill, all together.
  late final int pending = plans.fold(0, (sum, e) => sum + unbilledOf(e));

  /// What is owed on the card now, as a positive amount.
  late final int debt = -_book.balance(card.id);

  int? get limit => card.limit;

  /// The credit left: the limit less what is owed and what instalments
  /// will still bill; null without a limit.
  int? get available {
    final l = limit;
    return l == null ? null : l - debt - pending;
  }

  /// How much of the limit is taken, from 0 to 1; null without a limit.
  double? get usedShare {
    final l = limit;
    if (l == null || l <= 0) return null;
    return ((debt + pending) / l).clamp(0, 1).toDouble();
  }

  /// The share taken, as a whole percent; null without a limit. Never
  /// below 0: an overpaid card has taken none of it, the more it has to
  /// spend said by [available]. Above 100 as it comes, so a book far
  /// over a small limit says by how much.
  int? get usedPercent {
    final l = limit;
    if (l == null || l <= 0) return null;
    final taken = debt + pending;
    return taken <= 0 ? 0 : percent(taken, l);
  }

  /// The share of the limit taken, in percent, from which a card is near
  /// its limit: as a budget's `warning`, one named number.
  static const nearLimitPercent = 80;

  /// Whether [nearLimitPercent] or more of the limit is taken.
  bool get nearLimit {
    final l = limit;
    return l != null && l > 0 && (debt + pending) * 100 >= l * nearLimitPercent;
  }

  /// The days of the cycle under way, from the last close to [nextClose],
  /// and how many have gone.
  int get cycleDays => nextClose.difference(end).inDays;
  int get daysGone => today.difference(end).inDays;

  /// When the statement can still be paid: [due], or the next business
  /// day when it falls on a weekend or a holiday. The stored due day is
  /// left as it is.
  BusinessDayAnswer<BusinessDate> get payBy => _book.payBy(due);

  /// The next close, as it may have been moved: the one that ends the
  /// cycle under way, the cycle that starts on [nextStart].
  late final DateTime nextClose = _book.nextClose(card);

  /// The first day of the cycle under way.
  DateTime get nextStart => end.add(const Duration(days: 1));

  /// The day [nextClose] was due before it was moved, if it was.
  DateTime get scheduledClose {
    for (final MapEntry(:key, :value) in card.closes.entries) {
      if (value == nextClose) return key;
    }
    return nextClose;
  }

  /// The billing days of the statement under way, as the card's schedule
  /// resolves them (its defaults when unset): a change takes effect from
  /// the next close (`until`), so the bill being counted toward is due by
  /// the new days. The statement and 帳戶 read the
  /// same.
  int get closingDay => _days.closing;
  int get dueDay => _days.due;

  late final BillingDays _days = _billing.billingDays(card);

  BillingPolicy get _billing => _book.billing;

  /// What entries on the card marked [mark] (by their mark, never a
  /// tag's words) came to this year, of those that count [today]
  /// ([countsOn]): a 預定 one joins on its day. A refund of one (an
  /// annual fee waived) takes back what it gives back.
  int markedThisYear(EntryMark mark) => _marked(mark).$1;

  /// What the card's entries marked [mark] came to this year and since
  /// the last close, read once from the card's own entries (its index,
  /// `ofAccount`), not the book's: kept for this summary.
  (int, int) _marked(EntryMark mark) => _markedBy[mark] ??= () {
    final year = DateTime.utc(today.year);
    var thisYear = 0;
    var sinceClose = 0;
    // From the first entry that can count: this year's, or after the
    // close; the older ones found by a search.
    final from = year.isBefore(end)
        ? year.subtract(const Duration(days: 1))
        : end;
    // Exception to as-of-today: where the walk starts; countedOn below.
    final after = _book.entriesAfter(card.id, from);
    for (final e in countedOn(after, today)) {
      if (e.date.isBefore(year) && !e.date.isAfter(end)) continue;
      final part = _markedPart(e, mark);
      if (!e.date.isBefore(year)) thisYear += part;
      if (e.date.isAfter(end)) sinceClose += part;
    }
    return (thisYear, sinceClose);
  }();

  final _markedBy = <EntryMark, (int, int)>{};

  /// What [e] adds to the card's total of [mark]: its amount when marked
  /// so, less it for a refund of one so marked, else nothing.
  int _markedPart(Entry e, EntryMark mark) {
    if (e.account != card.id) return 0;
    if (e.mark == mark) return e.amount;
    final of = e.refundOf;
    if (of != null && _book.byId(of)?.mark == mark) return -e.amount;
    return 0;
  }

  /// What entries on the card marked [mark] came to since the last
  /// close: the cycle not billed yet, of those that count [today].
  int markedSinceClose(EntryMark mark) => _marked(mark).$2;

  /// The transfer that pays the statement from the main account; null
  /// when nothing is owed.
  Entry? get payment => owed == 0
      ? null
      : TransferDrafts(main: _book.mainAccount, today: today).payInto(
          card.id,
          amount: owed,
          note: '${card.name}${CardWords.payment}',
        );

  /// A spending on the card, to fill in.
  Entry get spending => Entry(
    id: '',
    date: today,
    type: EntryType.expense,
    amount: 0,
    account: card.id,
  );

  /// A cashback credit ([EntryType.income]) or an annual fee
  /// ([EntryType.expense]) on the card, to fill in.
  Entry extra(EntryType type) {
    final reward = type == EntryType.income;
    return Entry(
      id: '',
      date: today,
      type: type,
      amount: 0,
      account: card.id,
      category: reward ? otherIncomeCategory : feeCategory,
      note: '${card.name}${reward ? Words.reward : Words.annualFee}',
      tags: [reward ? Words.reward : Words.annualFee],
      mark: reward ? EntryMark.reward : EntryMark.annualFee,
    );
  }
}
