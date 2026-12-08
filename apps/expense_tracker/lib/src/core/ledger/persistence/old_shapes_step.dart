// Exception to ledger words: the archived account the step makes for
// records naming an account the book does not keep is written as data,
// with its name, as a new book's first accounts are.
//
// Book step 9 (D153): the old shapes of JRN-01, 02, 05 and 09 put right
// once, as the book is brought up. Of the others, and of these where no
// rate of the very day is kept, nothing is changed: the 待檢查紀錄 page
// lists them for the person (D47), their figures as they were.
import 'dart:convert';

import 'package:core/foundation_values.dart' show BoardSide;
import 'package:core/fx/dated_figures.dart' show FoundOn;
import 'package:storage/storage.dart';

import '../journal/book_mapping.dart';
import '../journal/old_shapes.dart';
import '../models/models.dart';
import '../repositories/market_data_repository.dart';
import '../../diagnostics/error_log.dart';
import '../../diagnostics/error_steps.dart';
import 'codec/book_settings_json.dart';
import 'codec/record_json.dart';
import 'codec/row_decoding.dart';
import 'market_rows.dart';
import 'record_version.dart';
import 'write_batch.dart';

/// The name of the archived account of [missingAccountId].
const missingAccountName = '找不到的帳戶';

/// Puts right, in the rows of [store], through [w], the records of the
/// book in an old shape the app can put right by itself (D153), and
/// keeps what it did under [autoFixSettingId], dated [today]:
///
/// - a record naming an account the book does not keep (JRN-09) names
///   instead the archived NT\$ account [missingAccountId], made once, as
///   the app read such an account before: an empty NT\$ bank account;
/// - foreign spending or income with no worth at home (JRN-01) is given
///   one, a transfer across currencies that does not say what arrived
///   (JRN-02) what arrived, at the rates of its own day, as 記一筆 works
///   them out (`MarketDataReader.toHomeOn`, `convertOn`);
/// - a transfer out of a foreign account with a fee (JRN-05) keeps no fee
///   and the fee becomes spending of its own on that account, under the
///   fee's category, worth at home at its day's rate.
///
/// Only a rate kept for the record's very day is taken: one of an earlier
/// day, or today's standing in, is a guess the person makes in the form.
/// Records in the trash are left as they are.
void putOldShapesRight(EncryptedDatabase store, RowWriter w, DateTime today) {
  final accountShelf = Collection.account.name;
  final entryShelf = Collection.entry.name;
  final accounts = <String, Account>{};
  for (final row in store.rows(shelf: accountShelf)) {
    if (_read(row.body, accountFromJson) case final a?) accounts[a.id] = a;
  }
  final categories = <Category>[];
  for (final row in store.rows(shelf: Collection.category.name)) {
    if (_read(row.body, categoryFromJson) case final c?) categories.add(c);
  }
  final market = readMarket(store.rows(shelf: marketShelf).toList());
  final rates = MarketDataRepository(
    rates: market.rates,
    sellRates: market.sellRates,
    history: datedOfMarket(market),
  );
  bool onTheDay(String code, DateTime day, {bool into = false}) {
    if (code == homeCode) return true;
    if (into) {
      final selling = rates.rateOn(code, day, side: BoardSide.selling);
      if (selling != null) return selling.found == FoundOn.theDay;
    }
    return rates.rateOn(code, day)?.found == FoundOn.theDay;
  }

  final fixes = <AutoFix>[];
  void fixed(String id, AutoFixKind kind, {String? made}) =>
      fixes.add(AutoFix(entry: id, kind: kind, on: today, made: made));
  for (final row in store.rows(shelf: entryShelf)) {
    var json = readableRecord(row.body);
    final read = _read(row.body, (j) => entryFromJsonBy(j, categories));
    if (json == null || read == null) continue;
    var e = read;
    var changed = false;
    // JRN-09 first, so what follows reads the account it now names.
    for (final key in const ['account', 'to']) {
      final id = json![key];
      if (id is! String || accounts.containsKey(id)) continue;
      if (!accounts.containsKey(missingAccountId)) {
        final made = Account(
          missingAccountId,
          missingAccountName,
          AccountKind.bank,
          0,
          archived: true,
        );
        accounts[missingAccountId] = made;
        w.put(
          accountShelf,
          missingAccountId,
          jsonEncode({...accountToJson(made), '_v': recordVersion}),
        );
      }
      json = {...json, key: missingAccountId};
      changed = true;
    }
    if (changed) {
      e = entryFromJsonBy(json!, categories);
      fixed(e.id, AutoFixKind.moved);
    }
    final shapes = BookMapping(
      accounts: accounts.values,
      categories: categories,
    ).map(e, 0).shapes;
    final currency = accounts[e.account]?.currency ?? homeCode;
    if (shapes.contains(OldShape.foreignWithoutHome) &&
        onTheDay(currency, e.date)) {
      if (rates.toHomeOn(e.amount, currency, e.date) case final home?) {
        json = {...json!, 'home': home};
        changed = true;
        fixed(e.id, AutoFixKind.home);
      }
    }
    final into = accounts[e.to]?.currency;
    if (shapes.contains(OldShape.crossCurrencyWithoutReceived) &&
        into != null &&
        onTheDay(currency, e.date) &&
        onTheDay(into, e.date, into: true)) {
      if (rates.convertOn(e.amount, currency, into, e.date) case final got?) {
        json = {...json!, 'received': got};
        changed = true;
        fixed(e.id, AutoFixKind.received);
      }
    }
    if (shapes.contains(OldShape.foreignTransferFee) &&
        onTheDay(currency, e.date)) {
      if (rates.toHomeOn(e.fee, currency, e.date) case final home?) {
        final spent = Entry(
          id: '${e.id}-fee',
          date: e.date,
          type: EntryType.expense,
          amount: e.fee,
          account: e.account,
          category: e.feeAs ?? feeCategory,
          note: e.note,
          home: home,
        );
        w.put(
          entryShelf,
          spent.id,
          jsonEncode({
            ...entryToJsonBy(spent, categories),
            '_v': recordVersion,
          }),
        );
        json = {...json!}
          ..remove('fee')
          ..remove('feeAs');
        changed = true;
        fixed(e.id, AutoFixKind.fee, made: spent.id);
      }
    }
    if (changed) {
      w.put(entryShelf, row.id, jsonEncode({...json!, '_v': recordVersion}));
    }
  }
  if (fixes.isEmpty) return;
  final kept = store.row(settingShelf, autoFixSettingId)?.body;
  w.put(
    settingShelf,
    autoFixSettingId,
    autoFixesBody([...autoFixesKept(kept), ...fixes]),
  );
}

/// The record of [body] as [decode] reads it; null for one that cannot be
/// read, left as it is (the book's opening reads it again, or sets it
/// aside), its failure noted.
T? _read<T>(String body, T Function(Map<String, Object?> json) decode) {
  final json = readableRecord(body);
  if (json == null) return null;
  try {
    return decode(json);
  } on Object catch (error, stack) {
    ErrorLog.instance.record(ErrorSteps.oldShapes, error, stack);
    return null;
  }
}
