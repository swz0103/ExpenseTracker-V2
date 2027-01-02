// The fields this version of the app reads of each kind of record, as
// record_json.dart writes them. A row can carry others: written by a later
// version, which added them without raising the record version since an
// earlier reader loses nothing by passing over them. They are kept as they
// are when the record is written again, so a record edited here does not
// lose what a later version put in it.

import 'capture_json.dart' show tradeUnread;
import 'record_json.dart' show markUnread, prepayUnread;

/// The fields read of each collection's records, by collection name;
/// `_v` and `_at`, the row's own version and time, are the data source's.
const recordFields = <String, Set<String>>{
  'account': {
    'id',
    'name',
    'kind',
    'opening',
    'currency',
    'icon',
    'closingDay',
    'dueDay',
    'limit',
    'archived',
    'inNetWorth',
    'principal',
    'place',
    'color',
    'rate',
    'months',
    'repay',
    'payFrom',
    'loanStart',
    'loanChangedOn',
    'loanAnchor',
    'loanPrepay',
    'loanTermsSeal',
    'brokerDiscount',
    'lastFour',
    'moreFours',
    'unbilledOpening',
    'closes',
    'history',
  },
  'category': {
    'id',
    'name',
    'icon',
    'color',
    'income',
    'parent',
    'parentId',
    'archived',
    'place',
    'outsideBudget',
    'standsFor',
  },
  'entry': {
    'id',
    'date',
    'type',
    'amount',
    'account',
    'category',
    'categoryId',
    'note',
    'to',
    'holding',
    'shares',
    'price',
    'recurring',
    'merchant',
    'tags',
    'parts',
    'fee',
    'tax',
    'refundOf',
    'installments',
    'average',
    'split',
    'dayTrade',
    'home',
    'received',
    'group',
    'mark',
    'settles',
    'feeAs',
    'feeAsId',
    'loanPeriod',
  },
  'budget': {
    'category',
    'categoryId',
    'limit',
    'warning',
    'carry',
    'carryTurns',
    'since',
    'earlier',
    'investing',
  },
  'goal': {
    'id',
    'name',
    'icon',
    'color',
    'target',
    'since',
    'due',
    'opening',
    'puts',
    'closedOn',
  },
  'capture': {
    'id',
    'amount',
    'day',
    'minute',
    'merchant',
    'lastFour',
    'kind',
    'invoice',
    'text',
    'trade',
    'unverified',
    'sources',
    'state',
  },
  'recurring': {
    'id',
    'name',
    'amount',
    'day',
    'account',
    'category',
    'categoryId',
    'active',
    'unit',
    'every',
    'start',
    'end',
    'income',
    'merchant',
    'auto',
    'skipped',
    'byHand',
    'openFrom',
    'firstDue',
    'movedBack',
    'earlierDays',
    'scheduledFrom',
  },
  'trash': {'on', 'entry', 'letGo', 'spentOn'},
  // The book's settings, book_settings_json.dart.
  'setting': {'discount', 'minimumFee', 'oddLotMinimumFee'},
};

/// Fields this version reads, but not every value of, by the record: one
/// it cannot read is kept as a later version wrote it, and
/// with an unread `loanPrepay` the seal it was kept for.
final _unread = <String, bool Function(Map<String, Object?>)>{
  'loanPrepay': (json) => prepayUnread(json['loanPrepay']),
  'loanTermsSeal': (json) => prepayUnread(json['loanPrepay']),
  'mark': (json) => markUnread(json['mark']),
  'trade': tradeUnread,
};

/// The row's own fields, kept by the data source beside each record.
const _rowFields = {'_v', '_at'};

/// The fields of [json], a record of [collection], that this version does
/// not read; null when there are none, as for nearly every row.
Map<String, Object?>? unknownFields(
  String collection,
  Map<String, Object?> json,
) {
  final known = recordFields[collection];
  if (known == null) return null;
  Map<String, Object?>? unknown;
  // By key, not by entry: every record of a book comes through here.
  for (final key in json.keys) {
    if (_rowFields.contains(key)) continue;
    if (known.contains(key) && !(_unread[key]?.call(json) ?? false)) {
      continue;
    }
    (unknown ??= {})[key] = json[key];
  }
  return unknown;
}
