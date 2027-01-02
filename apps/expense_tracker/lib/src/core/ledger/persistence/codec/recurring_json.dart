import '../../models/models.dart';
import 'category_refs.dart';
import 'field_reads.dart';

/// A recurring item as its row keeps it: what is not set is left out.
Map<String, Object?> recurringToJson(Recurring r, [CategoryRefs? refs]) => {
  'id': r.id,
  'name': r.name,
  'amount': r.amount,
  'day': r.day,
  'account': r.account,
  ...categoryRef('category', r.category, refs?.idOf),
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

/// The item [json] keeps; a [FormatException] when it is not one.
Recurring recurringFromJson(Map<String, Object?> json, [CategoryRefs? refs]) =>
    readRecord(
      () => Recurring(
        id: needWords(json, 'id'),
        name: needWords(json, 'name'),
        amount: intOf(json['amount']),
        day: intOf(json['day']),
        account: needWords(json, 'account'),
        category: switch (categoryNameOf(json, 'category', refs)!) {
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
