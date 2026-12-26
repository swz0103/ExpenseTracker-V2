import 'package:core/foundation_values.dart' show Currency;
import 'package:core/time/utc_days.dart';
import 'package:design/display/amount.dart';
import 'package:design/words/words.dart';
import 'package:flutter/material.dart' show DateTimeRange;

import '../../../core/ledger/ledger.dart';
import '../../../core/messages/flow_messages.dart';

/// Kinds the record list can be narrowed to.
enum KindFilter {
  all(Words.all),
  expense(Words.expense),
  income(Words.income),
  card(FlowWords.cards),
  transfer(Words.transfer),
  investment(Words.investment);

  const KindFilter(this.label);

  final String label;

  /// Whether [e] is of this kind; 信用卡 is every entry a card of [accounts]
  /// has a part in, payments too.
  bool shows(AccountReader accounts, Entry e) => switch (this) {
    all => true,
    expense => e.type == EntryType.expense,
    income => e.type == EntryType.income || e.type == EntryType.dividend,
    card => [
      e.account,
      ?e.to,
    ].any((id) => accounts.byId(id)?.kind == AccountKind.card),
    transfer => e.type == EntryType.transfer,
    investment => e.isInvestment,
  };
}

/// What the record list is narrowed to: a kind, an account, a category,
/// a span of days in place of the month, and bounds on the amount. Each
/// is unset (null, or every kind) when it does not narrow anything.
final class EntryFilter {
  const EntryFilter({
    this.kind = KindFilter.all,
    this.account,
    this.category,
    this.range,
    this.least,
    this.most,
  });

  final KindFilter kind;
  final String? account;

  /// Entries of this category, its subcategories or a split part in it.
  final String? category;

  /// A span of days in place of the month; null shows the month.
  final DateTimeRange? range;

  /// The bounds, in NT\$ as reports count an entry ([Entry.worth]); null
  /// for no bound.
  final int? least;
  final int? most;

  bool get boundsAmount => least != null || most != null;

  /// How many of the filters narrow the list.
  int get count => [
    kind != KindFilter.all,
    range != null,
    boundsAmount,
    account != null,
    category != null,
  ].where((on) => on).length;

  /// Those on besides the kind, which 紀錄 shows as pills of its own.
  int get countBesideKind => count - (kind == KindFilter.all ? 0 : 1);

  EntryFilter withKind(KindFilter kind) => EntryFilter(
    kind: kind,
    account: account,
    category: category,
    range: range,
    least: least,
    most: most,
  );

  EntryFilter withoutAccount() => EntryFilter(
    kind: kind,
    category: category,
    range: range,
    least: least,
    most: most,
  );

  EntryFilter withoutCategory() => EntryFilter(
    kind: kind,
    account: account,
    range: range,
    least: least,
    most: most,
  );

  EntryFilter withoutRange() => EntryFilter(
    kind: kind,
    account: account,
    category: category,
    least: least,
    most: most,
  );

  EntryFilter withoutAmounts() => EntryFilter(
    kind: kind,
    account: account,
    category: category,
    range: range,
  );

  /// Whether [e] is shown; [categories] knows which is under which.
  bool shows(AccountReader accounts, CategoryReader categories, Entry e) {
    final range = this.range;
    final least = this.least;
    final most = this.most;
    final account = this.account;
    final category = this.category;
    if (!kind.shows(accounts, e)) return false;
    if (range != null) {
      final day = dayOf(e.date);
      if (day.isBefore(dayOf(range.start)) || day.isAfter(dayOf(range.end))) {
        return false;
      }
    }
    if (least != null && e.worth < least) return false;
    if (most != null && e.worth > most) return false;
    if (account != null && e.account != account && e.to != account) {
      return false;
    }
    // Under the category: its subcategories and split parts included
    // (D54), as budgets and reports count it.
    return category == null ||
        entryIsUnder(e, category, (name) => categories.byName(name).parent);
  }

  /// The amount bounds as words, such as 金額 100–500.
  String get amountLabel => switch ((least, most)) {
    (final least?, final most?) => FlowWords.amountBetween(
      _figures(least),
      _figures(most),
    ),
    (final least?, null) => FlowWords.amountFrom(_figures(least)),
    (null, final most?) => FlowWords.amountUpTo(_figures(most)),
    _ => '',
  };

  /// A bound, of what an entry is worth in the home currency.
  static String _figures(int bound) => figuresIn(bound, Currency.ntd);
}
