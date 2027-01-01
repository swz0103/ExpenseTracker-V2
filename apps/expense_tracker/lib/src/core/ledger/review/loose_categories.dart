import 'package:core/foundation_values.dart' show PublicId;

import '../models/models.dart';

/// A category's name the book's records are under while no category has
/// it: it is in no list of categories, no budget of another counts it, and
/// nothing offers it. Once a category has the name again, each record is
/// under that one (`NamedByName`).
final class LooseCategory {
  const LooseCategory(
    this.name, {
    required this.income,
    this.entries = 0,
    this.fees = 0,
    this.recurring = 0,
    this.subcategories = 0,
    this.budget = false,
  });

  final String name;

  /// Whether it is income's: none of its uses is spending.
  final bool income;

  /// How many entries are under it, whole or in part.
  final int entries;

  /// How many transfers have their fee under it.
  final int fees;

  /// How many recurring items book under it.
  final int recurring;

  /// How many categories are kept as under it.
  final int subcategories;

  /// Whether a budget is set for it.
  final bool budget;
}

/// How many of the book's entries are under each category's name, one a
/// category has or not. `ReviewIndex` keeps it entry by entry, so neither
/// a save nor a category renamed reads the book again for it.
final class NamesUsed {
  /// Each name with the entries under it as income, those as spending,
  /// and the transfers whose fee is.
  final _uses = <String, ({int income, int spending, int fees})>{};

  /// Counts [e] in, or out when [by] is -1. A trade and a transfer are
  /// under the name of their kind, which is no category's, but a
  /// transfer's fee is spending; an adjustment is under none
  /// (`Entry.isReconciliation`), nor is a past trade.
  void count(Entry e, int by) {
    if (e.isPast) return;
    switch (e.type) {
      case EntryType.buy || EntryType.sell:
        return;
      case EntryType.transfer:
        if (e.fee > 0) _add(e.feeAs ?? feeCategory, fees: by);
      case EntryType.expense || EntryType.income || EntryType.dividend:
        if (e.isReconciliation) return;
        final income = e.type != EntryType.expense && !e.isRefund;
        _addOf(e.category, income, by);
        if (e.parts.isEmpty) return;
        for (final name in {for (final (name, _) in e.parts) name}) {
          if (name != e.category) _addOf(name, income, by);
        }
    }
  }

  void _addOf(String name, bool income, int by) =>
      income ? _add(name, income: by) : _add(name, spending: by);

  void _add(String name, {int income = 0, int spending = 0, int fees = 0}) {
    final was = _uses[name] ?? (income: 0, spending: 0, fees: 0);
    _uses[name] = (
      income: was.income + income,
      spending: was.spending + spending,
      fees: was.fees + fees,
    );
  }
}

/// Every name records are under that no category of [categories] has:
/// left by an older version, by an undo or by a file read in. In the
/// order of their names: those of the entries ([used]), the [recurring]
/// items, the [budgets] and the subcategories.
///
/// The id of a category whose row is set aside is no name to give a
/// category: it is told with the rows set aside, and left out.
List<LooseCategory> looseCategoriesOf({
  required NamesUsed used,
  required List<Category> categories,
  required List<Recurring> recurring,
  required List<Budget> budgets,
}) {
  final kept = {'', for (final c in categories) c.name};
  final found = <String, _Uses>{};
  void use(String? name, bool income, void Function(_Uses) count) {
    if (name == null || kept.contains(name) || PublicId.isOne(name)) return;
    final uses = found[name] ??= _Uses();
    if (!income) uses.income = false;
    count(uses);
  }

  for (final MapEntry(key: name, value: u) in used._uses.entries) {
    final entries = u.income + u.spending;
    if (entries + u.fees == 0) continue;
    use(
      name,
      u.spending + u.fees == 0,
      (uses) => uses
        ..entries = entries
        ..fees = u.fees,
    );
  }
  for (final r in recurring) {
    use(r.category, r.income, (u) => u.recurring++);
  }
  for (final b in budgets) {
    if (b.tag != null ||
        b.category == allSpending ||
        b.category == allInvesting) {
      continue;
    }
    use(b.category, false, (u) => u.budget = true);
  }
  for (final c in categories) {
    use(c.parent, c.income, (u) => u.subcategories++);
  }
  return [
    for (final name in found.keys.toList()..sort())
      if (found[name] case final u?)
        LooseCategory(
          name,
          income: u.income,
          entries: u.entries,
          fees: u.fees,
          recurring: u.recurring,
          subcategories: u.subcategories,
          budget: u.budget,
        ),
  ];
}

/// What [looseCategoriesOf] counts of a name as it meets it.
final class _Uses {
  var income = true;
  var entries = 0;
  var fees = 0;
  var recurring = 0;
  var subcategories = 0;
  var budget = false;
}
