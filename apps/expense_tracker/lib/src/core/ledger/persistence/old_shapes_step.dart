// Book step 9 (D153): the old shapes of JRN-01, 02, 05 and 09 put right
// once, as the book is brought up. Of the others, and of these where no
// rate of the very day is kept, nothing is changed: the 待檢查紀錄 page
// lists them for the person (D47), their figures as they were. Book step
// 10 (review 112) repairs what the first release of step 9 left.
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

/// The archived account of [missingAccountId] as step 9 makes it: an
/// empty NT\$ bank account, as the app read an account the book does not
/// keep before, and outside net worth, where the journal posted such
/// records (R112-1): moving them into it changes no figure.
const missingAccount = Account(
  missingAccountId,
  missingAccountName,
  AccountKind.bank,
  0,
  archived: true,
  inNetWorth: false,
);

/// Puts right, in the rows of [store], through [w], the records of the
/// book in an old shape the app can put right by itself (D153), and
/// keeps what it did under [autoFixSettingId], dated [today]:
///
/// - a record naming an account the book does not keep (JRN-09) names
///   instead [missingAccount], made once, the account it named kept in
///   the fix ([AutoFix.from]). An account whose row is kept but cannot be
///   read, or that a later version wrote, is kept all the same (R112-3):
///   a record naming it is left exactly as it is. A transfer between two
///   accounts the book does not keep is left as it is too, listed for the
///   person (R112-7): moved, it would be a transfer to itself;
/// - foreign spending or income with no worth at home (JRN-01) is given
///   one, a transfer across currencies that does not say what arrived
///   (JRN-02) what arrived, at the rates of its own day, as 記一筆 works
///   them out (`MarketDataReader.toHomeOn`, `convertOn`);
/// - a transfer out of a foreign account with a fee (JRN-05) keeps no fee
///   and the fee becomes spending of its own on that account, under the
///   fee's category, worth at home at its day's rate. The transfer keeps
///   the fee's category, kept by name or by id alike, only when it repays
///   a loan, where it marks the repayment as paid apart from its interest
///   (`BalanceService.loanUnmarked`); any other loses it (R112-6).
///
/// Only a rate kept for the record's very day is taken: one of an earlier
/// day, or today's standing in, is a guess the person makes in the form.
/// Records in the trash are left as they are.
void putOldShapesRight(RowStore store, RowWriter w, DateTime today) {
  final accountShelf = Collection.account.name;
  final entryShelf = Collection.entry.name;
  final accounts = <String, Account>{};
  // Every account with a row, read or set aside: none of them is missing.
  final kept = <String>{};
  for (final row in store.rows(shelf: accountShelf)) {
    kept.add(row.id);
    if (_read(row.body, accountFromJson) case final a?) {
      accounts[a.id] = a;
      kept.add(a.id);
    }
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
  void fixed(String id, AutoFixKind kind, {String? made, String? from}) => fixes
      .add(AutoFix(entry: id, kind: kind, on: today, made: made, from: from));
  // Made again only when 找不到的帳戶 joins the accounts.
  var mapping = BookMapping(accounts: accounts.values, categories: categories);
  for (final row in store.rows(shelf: entryShelf)) {
    // Each row decoded once (R112-5): read, then made an entry.
    var json = readableRecord(row.body);
    if (json == null) continue;
    final read = _decoded(json, (j) => entryFromJsonBy(j, categories));
    if (read == null) continue;
    final named = [
      for (final key in const ['account', 'to'])
        if (json[key] case final String id when id.isNotEmpty) (key, id),
    ];
    // An account set aside: the record is left for a version that reads it.
    if (named.any((n) => kept.contains(n.$2) && !accounts.containsKey(n.$2))) {
      continue;
    }
    final missing = [
      for (final n in named)
        if (!kept.contains(n.$2)) n,
    ];
    // Two accounts not kept, or one named twice: left, listed.
    if (missing.length > 1) continue;
    var e = read;
    var changed = false;
    // JRN-09 first, so what follows reads the account it now names.
    if (missing case [(final key, final id)]) {
      if (!accounts.containsKey(missingAccountId)) {
        accounts[missingAccountId] = missingAccount;
        kept.add(missingAccountId);
        mapping = BookMapping(
          accounts: accounts.values,
          categories: categories,
        );
        w.put(
          accountShelf,
          missingAccountId,
          jsonEncode({...accountToJson(missingAccount), '_v': recordVersion}),
        );
      }
      json = {...json, key: missingAccountId};
      e = entryFromJsonBy(json, categories);
      changed = true;
      fixed(e.id, AutoFixKind.moved, from: id);
    }
    // The shapes put right here are all of money in another currency: a
    // record wholly in NT\$ is not mapped (R112-5).
    final currency = accounts[e.account]?.currency ?? homeCode;
    final into = accounts[e.to]?.currency;
    final acrossOrForeign =
        currency != homeCode ||
        (e.type == EntryType.transfer && (into ?? homeCode) != currency);
    final shapes = acrossOrForeign
        ? mapping.map(e, 0).shapes
        : const <OldShape>{};
    if (shapes.contains(OldShape.foreignWithoutHome) &&
        onTheDay(currency, e.date)) {
      if (rates.toHomeOn(e.amount, currency, e.date) case final home?) {
        json = {...json, 'home': home};
        changed = true;
        fixed(e.id, AutoFixKind.home);
      }
    }
    if (shapes.contains(OldShape.crossCurrencyWithoutReceived) &&
        into != null &&
        onTheDay(currency, e.date) &&
        onTheDay(into, e.date, into: true)) {
      if (rates.convertOn(e.amount, currency, into, e.date) case final got?) {
        json = {...json, 'received': got};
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
        json = {...json}..remove('fee');
        if (accounts[e.to]?.kind != AccountKind.loan) {
          json
            ..remove('feeAs')
            ..remove('feeAsId');
        }
        changed = true;
        fixed(e.id, AutoFixKind.fee, made: spent.id);
      }
    }
    if (changed) {
      w.put(entryShelf, row.id, jsonEncode({...json, '_v': recordVersion}));
    }
  }
  if (fixes.isEmpty) return;
  final before = store.row(settingShelf, autoFixSettingId)?.body;
  w.put(
    settingShelf,
    autoFixSettingId,
    autoFixesBody([...autoFixesKept(before), ...fixes]),
  );
}

/// Book step 10 (review 112): what the first release of step 9 left,
/// repaired. It made [missingAccountId] counted in net worth, so the
/// records it moved there changed net worth (R112-1). The account is put
/// outside net worth, as [missingAccount] is made now, while it still
/// stands as step 9 made it (archived, its name, an empty NT\$ bank
/// account); one the person has made their own is left as they made it.
/// The accounts the records it moved named were kept nowhere in the book
/// and cannot be told again (the copy kept before the upgrade holds them).
/// Nothing is done twice: an account outside net worth is left.
///
/// What the first release did to a fee's category (R112-6: `feeAsId`
/// left on a transfer that is no loan's repayment, `feeAs` kept by name
/// taken off one that is) is not repaired: only preview builds ran it.
void keepMissingAccountOut(RowStore store, RowWriter w) {
  final shelf = Collection.account.name;
  final body = store.row(shelf, missingAccountId)?.body;
  final json = body == null ? null : readableRecord(body);
  final a = body == null ? null : _read(body, accountFromJson);
  if (json == null || a == null || !a.inNetWorth) return;
  final asMade =
      a.archived &&
      a.name == missingAccount.name &&
      a.kind == missingAccount.kind &&
      a.opening == missingAccount.opening &&
      a.currency == missingAccount.currency;
  if (!asMade) return;
  w.put(shelf, missingAccountId, jsonEncode({...json, 'inNetWorth': false}));
}

/// The record of [body] as [decode] reads it; null for one that cannot be
/// read, left as it is (the book's opening reads it again, or sets it
/// aside), its failure noted.
T? _read<T>(String body, T Function(Map<String, Object?> json) decode) {
  final json = readableRecord(body);
  return json == null ? null : _decoded(json, decode);
}

/// [json], a row read, as [decode] makes it; null when it cannot, its
/// failure noted.
T? _decoded<T>(
  Map<String, Object?> json,
  T Function(Map<String, Object?> json) decode,
) {
  try {
    return decode(json);
  } on Object catch (error, stack) {
    ErrorLog.instance.record(ErrorSteps.oldShapes, error, stack);
    return null;
  }
}
