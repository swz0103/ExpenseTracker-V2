import 'dart:convert';

import 'package:core/foundation_values.dart' show BusinessDate;

import '../../../core/ledger/ledger.dart';
import '../../../core/ledger/persistence/codec/record_json.dart';
import 'compose_form.dart';
import '../../../core/diagnostics/error_log.dart';
import '../../../core/diagnostics/error_steps.dart';
import '../../../core/formatting/json_fields.dart';

/// A sum on the keypad as it was typed, such as `12−20`, and the figure it
/// was typed into.
typedef TypedSum = ({String field, String keys});

/// A form put aside with 暫存, or kept as the app left the screen: the
/// entry as it stood, and what is not part of the entry until it is saved
/// or never will be, such as its receipt photo and a sum half typed.
final class ComposeDraft {
  const ComposeDraft(
    this.entry, {
    this.receipt,
    this.lent,
    this.savedOn,
    this.picked = const {},
    this.price,
    this.sum,
    this.under,
  });

  /// [form] put aside on [today]: what was typed, not what was worked out
  /// from it, with the [sum] its keypad was on. A foreign amount's worth in
  /// NT\$ and what a transfer between currencies delivers are kept only
  /// when typed, so a form taken back on a later day works them out at that
  /// day's rate.
  ComposeDraft.of(ComposeForm form, DateTime today, {TypedSum? sum})
    : this(
        form
            .build(wholeSplit: true)
            .withWorth(home: form.home, received: form.received),
        receipt: form.receipt,
        lent: form.lent,
        savedOn: today,
        picked: {
          if (form.accountPicked) DraftPick.account,
          if (form.categoryPicked) DraftPick.category,
        },
        price: form.loosePrice,
        sum: sum,
      );

  final Entry entry;
  final String? receipt;

  /// The day it was put aside; null for a draft kept before this was.
  final DateTime? savedOn;

  /// The day the form opens on [today]: a draft dated the day it was put
  /// aside was left on 今天, so it follows today; a day picked otherwise
  /// stays.
  DateTime dateOn(DateTime today) {
    final saved = savedOn;
    if (saved == null) return entry.date;
    return BusinessDate.of(entry.date) == BusinessDate.of(saved)
        ? today
        : entry.date;
  }

  /// What was paid in the spending for others, by person.
  final List<(String, int)>? lent;

  /// What the person picked themselves, which a merchant picked after the
  /// draft comes back leaves as it is.
  final Set<DraftPick> picked;

  /// The price of a trade whose shares are not typed yet: the entry holds
  /// only what shares and price come to. Null when there is none.
  final double? price;

  /// The sum the keypad was on; null for a plain number, which the entry
  /// holds.
  final TypedSum? sum;

  /// The form put aside on the same tab before this one and never opened
  /// since, as text: there again once this one is done with.
  final String? under;

  /// This draft over the one kept as [under].
  ComposeDraft over(String? under) => ComposeDraft(
    entry,
    receipt: receipt,
    lent: lent,
    savedOn: savedOn,
    picked: picked,
    price: price,
    sum: sum,
    under: under,
  );

  /// The draft without its photo, which goes along from tab to tab.
  ComposeDraft get withoutPhoto => ComposeDraft(
    entry,
    lent: lent,
    savedOn: savedOn,
    picked: picked,
    price: price,
    sum: sum,
  );

  /// The draft as text, to keep: with [categories], the book's, its
  /// category and each part's by id, so a category renamed since is
  /// found under its new name.
  String toJson([Iterable<Category>? categories]) => jsonEncode({
    'entry': categories == null
        ? entryToJson(entry)
        : entryToJsonBy(entry, categories),
    'receipt': ?receipt,
    if (savedOn case final day?) 'savedOn': BusinessDate.of(day).toString(),
    if (lent case final shares?)
      'lent': [
        for (final (p, a) in shares) [p, a],
      ],
    if (picked.isNotEmpty) 'picked': [for (final p in picked) p.name],
    'price': ?price,
    if (sum case (:final field, :final keys)?)
      'sum': {'field': field, 'keys': keys},
    'under': ?_readable(under),
  });

  /// [kept] as the map it was written from; null when it is no such text.
  static Map<String, Object?>? _readable(String? kept) {
    if (kept == null) return null;
    try {
      return JsonFields.decode(kept).json;
    } on FormatException catch (error, stack) {
      // Not a form that could be opened again: nothing to keep of it.
      ErrorLog.instance.record(ErrorSteps.draft, error, stack);
      return null;
    }
  }

  /// What the keypad types: figures, the point and the four operations.
  static final _keypad = RegExp(r'^[0-9.+−×÷]{1,40}$');

  /// The draft kept as [json], its categories found among [categories];
  /// null when there is none, or it cannot be read, which leaves it out
  /// rather than stopping the form.
  static ComposeDraft? read(String? json, [Iterable<Category>? categories]) {
    if (json == null) return null;
    try {
      if (jsonDecode(json)
          case {'entry': final Map<String, Object?> entry} &&
              final Map<String, Object?> map) {
        final fields = JsonFields(map), sum = fields.object('sum');
        return ComposeDraft(
          categories == null
              ? entryFromJson(entry)
              : entryFromJsonBy(entry, categories),
          receipt: fields.text('receipt'),
          lent: switch (map['lent']) {
            final List<Object?> shares => [
              for (final p in shares)
                if (p case [final String person, final int amount])
                  (person, amount),
            ],
            _ => null,
          },
          savedOn: switch (fields.text('savedOn')) {
            final day? => BusinessDate.parse(day).asUtcMidnight,
            null => null,
          },
          picked: {
            for (final name in fields.texts('picked') ?? const <String>[])
              ?DraftPick.values.asNameMap()[name],
          },
          price: switch (map['price']) {
            final num price when price > 0 => price.toDouble(),
            _ => null,
          },
          sum: switch ((sum?.text('field'), sum?.text('keys'))) {
            (final field?, final keys?) when _keypad.hasMatch(keys) => (
              field: field,
              keys: keys,
            ),
            _ => null,
          },
          under: switch (fields.object('under')) {
            final under? => jsonEncode(under.json),
            null => null,
          },
        );
      }
      return null;
    } on Object catch (error, stack) {
      // A form that cannot be read is left out.
      ErrorLog.instance.record(ErrorSteps.draft, error, stack);
      return null;
    }
  }
}

/// Forms put aside with 暫存, by tab, kept in the ledger they were
/// written for, so they outlast the app being closed by the phone.
final class ComposeDrafts {
  const ComposeDrafts(this._drafts, this._commands, this._categories);

  final DraftReader _drafts;
  final AttachmentCommands _commands;

  /// The book's categories, by whose ids a draft names its own.
  final CategoryReader _categories;

  ComposeDraft? operator [](ComposeMode tab) => read(textOf(tab));

  void operator []=(ComposeMode tab, ComposeDraft draft) =>
      _commands.setDraft(tab.name, draft.toJson(_categories.all));

  /// The form put aside on [tab] as the book holds it, to [put] back later
  /// just as it was; null when there is none.
  String? textOf(ComposeMode tab) => _drafts.of(tab.name);

  /// Puts [text] of [textOf] on [tab] again, or nothing when null.
  void put(ComposeMode tab, String? text) => _commands.setDraft(tab.name, text);

  /// The form [text] of [textOf] holds.
  ComposeDraft? read(String? text) => ComposeDraft.read(text, _categories.all);

  /// Done with the form on [tab]; one it was put aside over is there again.
  void remove(ComposeMode tab) => put(tab, this[tab]?.under);
}

/// What [form] holds, as text to tell whether it changed since it opened:
/// the entry without the ids each building gives anew, a price whose shares
/// are not typed yet, and what it paid for others. Its photo is not in
/// it: that goes along from tab to tab.
String formPrint(ComposeForm form) {
  final entry = entryToJson(form.build())..remove('id');
  return jsonEncode([
    entry,
    form.loosePrice,
    [
      for (final (person, share) in form.lent ?? const <(String, int)>[])
        [person, share],
    ],
  ]);
}

/// What the person picked on a form put aside ([ComposeDraft.picked]).
enum DraftPick { account, category }
