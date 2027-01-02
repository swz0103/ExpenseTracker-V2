import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:domain/credit_cards.dart' show CardScheduleChange;
import 'package:ledger_trade_costs/calc/broker_discount.dart'
    show BrokerDiscountRange;

import '../../models/models.dart';
import 'category_refs.dart';
import 'field_reads.dart';
import 'same_values.dart';

// The ledger's records as JSON, as the data source keeps them and a backup
// carries them. Each reader takes what its writer wrote and fills in the
// defaults for what was left out; anything else is a FormatException.

/// [a] as JSON, with its loan's [loan] terms kept flat beside its other
/// fields (the terms are not on the account, the shape on disk is
/// as before).
Map<String, Object?> accountToJson(Account a, [LoanTerms? loan]) => {
  'id': a.id,
  'name': a.name,
  'kind': a.kind.name,
  'opening': a.opening,
  if (a.currency != homeCode) 'currency': a.currency,
  'icon': ?a.icon,
  'closingDay': ?a.closingDay,
  'dueDay': ?a.dueDay,
  'limit': ?a.limit,
  if (a.archived) 'archived': true,
  if (!a.inNetWorth) 'inNetWorth': false,
  'principal': ?a.principal,
  'place': ?a.place,
  'color': ?a.color,
  'rate': ?loan?.rate,
  'months': ?loan?.months,
  'repay': ?loan?.repay?.name,
  'payFrom': ?loan?.payFrom,
  if (loan?.start case final start?) 'loanStart': dayText(start),
  if (loan?.changedOn case final changed?) 'loanChangedOn': dayText(changed),
  if (loan?.anchor case final anchor?)
    'loanAnchor': {'periods': anchor.periods, 'asOf': dayText(anchor.asOf)},
  if (loan?.prepay case final prepay?)
    'loanPrepay': {
      'kind': prepay.kind.name,
      'on': dayText(prepay.on),
      'keep': ?prepay.keep,
    },
  // What the prepayment was kept for.
  if (loan?.prepay != null) 'loanTermsSeal': loan!.seal,
  'brokerDiscount': ?a.brokerDiscount,
  'lastFour': ?a.lastFour,
  if (a.moreFours.isNotEmpty) 'moreFours': a.moreFours,
  if (a.unbilledOpening case (:final owed, :final on))
    'unbilledOpening': {'owed': owed, 'on': dayText(on)},
  if (a.closes.isNotEmpty)
    'closes': {
      for (final MapEntry(:key, :value) in a.closes.entries)
        dayText(key): dayText(value),
    },
  if (a.history.isNotEmpty)
    'history': [
      for (final h in a.history)
        {
          'until': h.until.toString(),
          'closingDay': h.closingDay,
          'dueDay': h.dueDay,
        },
    ],
};

/// A loan's terms, kept flat beside the account's other fields; null when
/// none is there.
LoanTerms? loanTermsFromJson(Map<String, Object?> json) {
  final terms = LoanTerms(
    rate: intOrNone(json['rate']),
    months: intOrNone(json['months']),
    repay: switch (json['repay']) {
      final String name => LoanRepay.values.byName(name),
      _ => null,
    },
    payFrom: wordsOrNone(json, 'payFrom'),
    start: switch (wordsOrNone(json, 'loanStart')) {
      final String day => dateOf(day),
      null => null,
    },
    changedOn: switch (wordsOrNone(json, 'loanChangedOn')) {
      final String day => dateOf(day),
      null => null,
    },
    anchor: switch (objectOrNone(json, 'loanAnchor')) {
      {'periods': final int periods, 'asOf': final String day}
          when periods >= 0 =>
        (periods: periods, asOf: dateOf(day)),
      null => null,
      _ => throw const FormatException('loanAnchor'),
    },
    prepay: _prepay(objectOrNone(json, 'loanPrepay')),
  ).sealedAs(wordsOrNone(json, 'loanTermsSeal'));
  return terms.isEmpty ? null : terms;
}

/// A loan's last prepayment choice; null when none is kept, when
/// what it keeps is no payment (a payment kept of nothing
/// would never pay the loan off), or for a way a later version knows and
/// this one does not, which the record then keeps as it is
/// ([prepayUnread]).
LoanPrepayChoice? _prepay(Map<String, Object?>? json) {
  if (json == null || prepayUnread(json)) return null;
  final kind = LoanPrepay.values.asNameMap()[json['kind']]!;
  final keep = intOrNone(json['keep']);
  if (keep != null && keep <= 0) return null;
  if (kind == LoanPrepay.shorten && keep == null) return null;
  return (kind: kind, on: dateOf(wordsOf(json['on'])), keep: keep);
}

/// Whether a kept `loanPrepay` is of a way this version does not know:
/// it is then not read, and kept as a later version
/// wrote it.
bool prepayUnread(Object? json) =>
    json is Map && !LoanPrepay.values.asNameMap().containsKey(json['kind']);

/// An account's own broker discount; null when none is kept, or when
/// what is kept is no discount a fee is charged at, which then takes the
/// phone-wide one (a book of a later version, or a damaged one).
int? _discount(Object? value) => switch (intOrNone(value)) {
  final int points when BrokerDiscountRange.holds(points) => points,
  _ => null,
};

/// A card's last four digits; null when none are kept, or when what is
/// kept is not four digits, by which no notice could name the card.
String? lastFourOf(Object? value) => switch (value) {
  final String digits when LastFour.holds(digits) => digits,
  _ => null,
};

Account accountFromJson(Map<String, Object?> json) => readRecord(
  () => Account(
    needWords(json, 'id'),
    needWords(json, 'name'),
    AccountKind.values.byName(needWords(json, 'kind')),
    intOf(json['opening']),
    currency: wordsOrNone(json, 'currency') ?? homeCode,
    icon: wordsOrNone(json, 'icon'),
    closingDay: intOrNone(json['closingDay']),
    dueDay: intOrNone(json['dueDay']),
    limit: intOrNone(json['limit']),
    archived: json['archived'] == true,
    inNetWorth: json['inNetWorth'] != false,
    principal: intOrNone(json['principal']),
    place: intOrNone(json['place']),
    color: intOrNone(json['color']),
    brokerDiscount: _discount(json['brokerDiscount']),
    lastFour: lastFourOf(json['lastFour']),
    moreFours: [
      for (final four in listOrNone(json, 'moreFours') ?? const [])
        ?lastFourOf(four),
    ],
    unbilledOpening: switch (objectOrNone(json, 'unbilledOpening')) {
      null => null,
      final part => (
        owed: intOf(part['owed']),
        on: dateOf(wordsOf(part['on'])),
      ),
    },
    closes: {
      for (final MapEntry(:key, :value)
          in (objectOrNone(json, 'closes') ?? const {}).entries)
        dateOf(key): dateOf(wordsOf(value)),
    },
    history: [
      for (final h in listOrNone(json, 'history') ?? const [])
        if (h case {
          'until': final String until,
          'closingDay': final int closingDay,
          'dueDay': final int dueDay,
        })
          CardScheduleChange(
            until: BusinessDate.parse(until),
            closingDay: closingDay,
            dueDay: dueDay,
          )
        else
          throw const FormatException('history'),
    ],
  ),
);

/// [c] as JSON. With [refs] its parent is kept by id, so a parent renamed
/// leaves it as it is.
Map<String, Object?> categoryToJson(Category c, [CategoryRefs? refs]) => {
  'id': c.id,
  'name': c.name,
  'icon': c.icon,
  'color': c.color,
  if (c.income) 'income': true,
  ..._ref('parent', c.parent, refs?.idNamed),
  if (c.archived) 'archived': true,
  'place': ?c.place,
  if (c.outsideBudget) 'outsideBudget': true,
  if (c.standsFor.isNotEmpty) 'standsFor': c.standsFor,
};

/// The category [categoryToJson] wrote; one kept before ids has none, and
/// is given one.
Category categoryFromJson(Map<String, Object?> json, [CategoryRefs? refs]) =>
    readRecord(
      () => Category(
        needWords(json, 'name'),
        needWords(json, 'icon'),
        intOf(json['color']),
        id: wordsOrNone(json, 'id'),
        income: json['income'] == true,
        parent: _refName(json, 'parent', refs),
        archived: json['archived'] == true,
        place: intOrNone(json['place']),
        outsideBudget: json['outsideBudget'] == true,
        standsFor: switch (listOrNone(json, 'standsFor')) {
          null => const [],
          final names => [for (final name in names) wordsOf(name)],
        },
      ),
    );

/// [e] as JSON, every field the screens keep.
/// With [refs] the category and each part's category are kept by id, so a
/// category renamed leaves the entry as it is.
Map<String, Object?> entryToJson(Entry e, [CategoryRefs? refs]) => {
  'id': e.id,
  'date': dayText(e.date),
  'type': e.type.name,
  'amount': e.amount,
  'account': e.account,
  if (e.category.isNotEmpty) ..._ref('category', e.category, refs?.idOf),
  if (e.note.isNotEmpty) 'note': e.note,
  'to': ?e.to,
  'holding': ?e.holding,
  if (e.shares != 0) 'shares': e.shares,
  'recurring': ?e.recurring,
  if (e.merchant.isNotEmpty) 'merchant': e.merchant,
  if (e.tags.isNotEmpty) 'tags': e.tags,
  if (e.parts.isNotEmpty)
    'parts': [
      for (final (name, amount) in e.parts)
        {
          ..._ref('name', name, refs?.idOf, idKey: 'categoryId'),
          'amount': amount,
        },
    ],
  if (e.fee != 0) 'fee': e.fee,
  if (e.feeAs case final feeAs?) ..._ref('feeAs', feeAs, refs?.idOf),
  'loanPeriod': ?e.loanPeriod,
  if (e.tax != 0) 'tax': e.tax,
  'refundOf': ?e.refundOf,
  if (e.installments != 0) 'installments': e.installments,
  if (e.average) 'average': true,
  if (e.split) 'split': true,
  if (e.dayTrade) 'dayTrade': true,
  'home': ?e.home,
  'received': ?e.received,
  'group': ?e.group,
  if (e.settles.isNotEmpty) 'settles': e.settles,
  'mark': ?e.mark?.name,
};

/// [e] as JSON with its category and each part's named by the id of the
/// one of [categories] so named: a record kept outside the book, such as
/// a form put aside, that follows a rename.
Map<String, Object?> entryToJsonBy(Entry e, Iterable<Category> categories) =>
    entryToJson(e, CategoryRefs(categories));

/// An entry from its record, as [entryToJsonBy] wrote it, each category
/// named by an id found by its name in [categories] now; an id none has
/// any longer is read as itself, a name the book does not know.
Entry entryFromJsonBy(
  Map<String, Object?> json,
  Iterable<Category> categories,
) => entryFromJson(json, CategoryRefs(categories));

/// An entry from its record, as [entryToJson] wrote it. With [same], the
/// values entries repeat (accounts, categories kept by name, merchants,
/// stocks, tags, short notes, days) are
/// shared with the entries read before through it ([SameValues]), as the
/// book opens. What it names by a name another category stands for is
/// under that one ([Entry.filed]).
Entry entryFromJson(
  Map<String, Object?> json, [
  CategoryRefs? refs,
  SameValues? same,
]) {
  final entry = _entryNamed(json, refs, same);
  return refs != null && refs.anyStanding ? entry.filed(refs.standing) : entry;
}

/// The entry of [json], under the names it is kept under.
Entry _entryNamed(
  Map<String, Object?> json,
  CategoryRefs? refs,
  SameValues? same,
) => readRecord(
  () => Entry(
    id: needWords(json, 'id'),
    date: switch (needWords(json, 'date')) {
      final day when same != null => same.day(day, dateOf),
      final day => dateOf(day),
    },
    type: EntryType.values.byName(needWords(json, 'type')),
    amount: intOf(json['amount']),
    account: _same(same, needWords(json, 'account')),
    category: _same(same, _refName(json, 'category', refs) ?? ''),
    note: switch (wordsOrNone(json, 'note')) {
      null => '',
      final note => same == null ? note : same.note(note),
    },
    to: _sameOrNone(same, wordsOrNone(json, 'to')),
    holding: _sameOrNone(same, wordsOrNone(json, 'holding')),
    shares: intOf(json['shares']),
    recurring: _sameOrNone(same, wordsOrNone(json, 'recurring')),
    merchant: _same(same, wordsOrNone(json, 'merchant') ?? ''),
    // None shares one empty list: a book's every entry comes through
    // here, most with neither, and each list made is one more object kept
    // and handed from the worker the book is read on.
    tags: switch (listOrNone(json, 'tags')) {
      null => const [],
      // Each once, where first written: a book an
      // import wrote twice into reads as one carrying it once.
      final tags => [
        ...{for (final t in tags) _same(same, t! as String)},
      ],
    },
    parts: switch (listOrNone(json, 'parts')) {
      null => const [],
      final parts => [
        for (final p in parts)
          if (p case {'amount': final int amount}
              when p is Map<String, Object?>)
            (
              _refName(p, 'name', refs, idKey: 'categoryId') ??
                  (throw const FormatException('parts')),
              amount,
            )
          else
            throw const FormatException('parts'),
      ],
    },
    fee: intOf(json['fee']),
    tax: intOf(json['tax']),
    refundOf: wordsOrNone(json, 'refundOf'),
    installments: intOf(json['installments']),
    average: json['average'] == true,
    split: json['split'] == true,
    // Only a sale is a day trade: an older version that kept the field
    // of a sale it changed into something else left it behind.
    dayTrade: json['dayTrade'] == true && json['type'] == EntryType.sell.name,
    home: intOrNone(json['home']),
    received: intOrNone(json['received']),
    group: wordsOrNone(json, 'group'),
    // A mark a later version knows and this one does not reads as none.
    mark: _marks[json['mark']],
    feeAs: _refName(json, 'feeAs', refs),
    loanPeriod: switch (intOrNone(json['loanPeriod'])) {
      final int period when period > 0 => period,
      _ => null,
    },
    settles: switch (listOrNone(json, 'settles')) {
      null => const [],
      final ids => [
        for (final id in ids)
          if (id is String) id else throw const FormatException('settles'),
      ],
    },
  ),
);

/// [json], an entry or a deleted one as kept in [collection], with the
/// mark of a reconciliation told by its shape alone
/// ([Entry.isReconciliationByShape]): it is to be named under another
/// category, and the shape would no longer tell it. Any other as it is.
Map<String, Object?> adjustmentMarked(
  String collection,
  Map<String, Object?> json,
) {
  Map<String, Object?> marked(Map<String, Object?> entry) =>
      entry['mark'] == null &&
          _entryNamed(entry, null, null).isReconciliationByShape
      ? {...entry, 'mark': EntryMark.reconciliation.name}
      : entry;
  return switch (json['entry']) {
    _ when collection == 'entry' => marked(json),
    final Map<String, Object?> entry when collection == 'trash' => {
      ...json,
      'entry': marked(entry),
    },
    _ => json,
  };
}

/// Each entry mark by its name, looked up once (not a map made for each
/// entry read).
final _marks = EntryMark.values.asNameMap();

/// Whether a kept entry `mark` is one this version does not know:
/// it is then read as none, and kept as a later version wrote it, so an
/// edit here does not drop it (as an app before this one drops 改記支出).
bool markUnread(Object? value) => value != null && !_marks.containsKey(value);

String _same(SameValues? same, String text) =>
    same == null ? text : same.text(text);

String? _sameOrNone(SameValues? same, String? text) =>
    text == null || same == null ? text : same.text(text);

/// The warning share a budget kept without `warning` has: a stored
/// format's default, so it never follows `Budget.defaultWarning` if that
/// changes (books written before would read another share). The two are
/// the same today (record_json_test holds that).
const storedBudgetWarning = 80;

Map<String, Object?> budgetToJson(Budget b, [CategoryRefs? refs]) => {
  ..._ref('category', b.category, refs?.idNamed),
  'limit': b.limit,
  if (b.warning != storedBudgetWarning) 'warning': b.warning,
  if (b.carry) 'carry': true,
  if (b.carryTurns.isNotEmpty)
    'carryTurns': [for (final turn in b.carryTurns) dayText(turn)],
  if (b.since case final since?) 'since': dayText(since),
  if (b.earlier.isNotEmpty)
    'earlier': [
      for (final step in b.earlier)
        {'until': dayText(step.until), 'limit': step.limit},
    ],
  if (b.investing) 'investing': true,
};

Budget budgetFromJson(Map<String, Object?> json, [CategoryRefs? refs]) =>
    readRecord(
      () => Budget(
        _refName(json, 'category', refs)!,
        intOf(json['limit']),
        warning: intOrNone(json['warning']) ?? storedBudgetWarning,
        carry: json['carry'] == true,
        carryTurns: [
          for (final turn in listOrNone(json, 'carryTurns') ?? const [])
            dateOf(wordsOf(turn)),
        ],
        since: switch (json['since']) {
          final String day => dateOf(day),
          _ => null,
        },
        // A book kept before the history has none: its one limit
        // counts for every month, as it did.
        earlier: switch (json['earlier']) {
          final List<Object?> steps => [
            for (final step in steps.cast<Map<String, Object?>>())
              BudgetStep(dateOf(wordsOf(step['until'])), intOf(step['limit'])),
          ],
          _ => const [],
        },
        investing: json['investing'] == true,
      ),
    );

Map<String, Object?> recurringToJson(Recurring r, [CategoryRefs? refs]) => {
  'id': r.id,
  'name': r.name,
  'amount': r.amount,
  'day': r.day,
  'account': r.account,
  ..._ref('category', r.category, refs?.idOf),
  if (!r.active) 'active': false,
  if (r.unit != RepeatUnit.month) 'unit': r.unit.name,
  if (r.every != 1) 'every': r.every,
  if (r.start case final start?) 'start': dayText(start),
  if (r.end case final end?) 'end': dayText(end),
  if (r.income) 'income': true,
  if (r.merchant.isNotEmpty) 'merchant': r.merchant,
  if (r.auto) 'auto': true,
  if (r.skipped.isNotEmpty)
    'skipped': [for (final d in r.skipped.toList()..sort()) dayText(d)],
  if (r.byHand.isNotEmpty)
    'byHand': [for (final d in r.byHand.toList()..sort()) dayText(d)],
  if (r.openFrom case final from?) 'openFrom': dayText(from),
  if (r.firstDue case final first?) 'firstDue': dayText(first),
  if (r.movedBack case final back?) 'movedBack': dayText(back),
  if (r.earlierDays.isNotEmpty)
    'earlierDays': [for (final d in r.earlierDays.toList()..sort()) dayText(d)],
  if (r.scheduledFrom case final from?) 'scheduledFrom': dayText(from),
};

Recurring recurringFromJson(Map<String, Object?> json, [CategoryRefs? refs]) =>
    readRecord(
      () => Recurring(
        id: needWords(json, 'id'),
        name: needWords(json, 'name'),
        amount: intOf(json['amount']),
        day: intOf(json['day']),
        account: needWords(json, 'account'),
        category: switch (_refName(json, 'category', refs)!) {
          final name => refs?.standing(name) ?? name,
        },
        active: json['active'] != false,
        unit: RepeatUnit.values.byName(wordsOrNone(json, 'unit') ?? 'month'),
        every: intOrNone(json['every']) ?? 1,
        start: switch (json['start']) {
          final String day => dateOf(day),
          _ => null,
        },
        end: switch (json['end']) {
          final String day => dateOf(day),
          _ => null,
        },
        income: json['income'] == true,
        merchant: wordsOrNone(json, 'merchant') ?? '',
        auto: json['auto'] == true,
        skipped: {
          for (final day in listOrNone(json, 'skipped') ?? const [])
            dateOf(wordsOf(day)),
        },
        byHand: {
          for (final day in listOrNone(json, 'byHand') ?? const [])
            dateOf(wordsOf(day)),
        },
        openFrom: switch (json['openFrom']) {
          final String day => dateOf(day),
          _ => null,
        },
        firstDue: switch (json['firstDue']) {
          final String day => dateOf(day),
          _ => null,
        },
        movedBack: switch (json['movedBack']) {
          final String day => dateOf(day),
          _ => null,
        },
        earlierDays: {
          for (final day in listOrNone(json, 'earlierDays') ?? const [])
            dateOf(wordsOf(day)),
        },
        scheduledFrom: switch (json['scheduledFrom']) {
          final String day => dateOf(day),
          _ => null,
        },
      ),
    );

Map<String, Object?> trashedToJson(Trashed t, [CategoryRefs? refs]) => {
  'on': dayText(t.on),
  'entry': entryToJson(t.entry, refs),
  if (t.letGo case final day?) 'letGo': dayText(day),
  if (t.spentOn case final day?) 'spentOn': dayText(day),
  if (t.since case final since?) ...{
    'clock': since.clock,
    'at': since.at.inMilliseconds,
  },
};

Trashed trashedFromJson(
  Map<String, Object?> json, [
  CategoryRefs? refs,
  SameValues? same,
]) => readRecord(
  () => Trashed(
    entryFromJson(needObject(json, 'entry'), refs, same),
    dateOf(needWords(json, 'on')),
    letGo: switch (json['letGo']) {
      final String day => dateOf(day),
      _ => null,
    },
    spentOn: switch (json['spentOn']) {
      final String day => dateOf(day),
      _ => null,
    },
    since: switch ((json['clock'], json['at'])) {
      (final int clock, final int at) => (
        clock: clock,
        // Exception to the motion scale: a kept count of time, not a
        // movement.
        at: Duration(milliseconds: at),
      ),
      _ => null,
    },
  ),
);

/// A category named [name] as it is kept under [key]: by its id, under
/// `${key}Id` (or [idKey]), when [idOf] knows it, else by the name.
Map<String, Object?> _ref(
  String key,
  String? name,
  String? Function(String name)? idOf, {
  String? idKey,
}) {
  if (name == null) return const {};
  final id = idOf?.call(name);
  return id == null ? {key: name} : {idKey ?? '${key}Id': id};
}

/// The name of the category [json] keeps under [key], by id or by name.
/// Up to 0.30.0 an id whose category was set aside was written back as the
/// name, so a name that is a category's id is that category.
String? _refName(
  Map<String, Object?> json,
  String key,
  CategoryRefs? refs, {
  String? idKey,
}) {
  final id = json[idKey ?? '${key}Id'];
  final kept = id is String ? id : wordsOrNone(json, key);
  return kept == null ? null : refs?.nameOf(kept) ?? kept;
}
