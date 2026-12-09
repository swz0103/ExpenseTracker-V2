import 'dart:convert';

import 'package:core/foundation_values.dart' show BusinessDate;

import '../../../core/ledger/ledger.dart';
import '../../../core/ledger/persistence/codec/record_json.dart';
import 'compose_form.dart';
import '../../../core/diagnostics/error_log.dart';
import '../../../core/diagnostics/error_steps.dart';

/// A form put aside with 暫存: the entry as it stood and the receipt
/// photo chosen for it, which is not part of the entry until it is saved.
final class ComposeDraft {
  const ComposeDraft(
    this.entry,
    this.receipt, [
    this.lent,
    this.savedOn,
    this.picked = const {},
  ]);

  /// [form] put aside on [today]: what was typed, not what was worked out
  /// from it. A foreign amount's worth in NT\$ and what a transfer
  /// between currencies delivers are kept only when typed, so a form
  /// taken back on a later day works them out at that day's rate (D58,
  /// review 43 9).
  ComposeDraft.of(ComposeForm form, DateTime today)
    : this(
        form.build().withWorth(home: form.home, received: form.received),
        form.receipt,
        form.lent,
        today,
        {
          if (form.accountPicked) DraftPick.account,
          if (form.categoryPicked) DraftPick.category,
        },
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
  /// draft comes back leaves as it is (ENT-05; review 109, R109-4).
  final Set<DraftPick> picked;

  /// The draft as text, to keep: with [categories], the book's, its
  /// category and each part's by id, so a category renamed since is
  /// found under its new name (review 44 3).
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
  });

  /// The draft kept as [json], its categories found among [categories];
  /// null when there is none, or it cannot be read, which leaves it out
  /// rather than stopping the form.
  static ComposeDraft? read(String? json, [Iterable<Category>? categories]) {
    if (json == null) return null;
    try {
      if (jsonDecode(json)
          case {'entry': final Map<String, Object?> entry} &&
              final Map<String, Object?> map) {
        return ComposeDraft(
          categories == null
              ? entryFromJson(entry)
              : entryFromJsonBy(entry, categories),
          switch (map['receipt']) {
            final String name => name,
            _ => null,
          },
          switch (map['lent']) {
            final List<Object?> shares => [
              for (final p in shares)
                if (p case [final String person, final int amount])
                  (person, amount),
            ],
            _ => null,
          },
          switch (map['savedOn']) {
            final String day => BusinessDate.parse(day).asUtcMidnight,
            _ => null,
          },
          switch (map['picked']) {
            final List<Object?> names => {
              for (final name in names) ?DraftPick.values.asNameMap()[name],
            },
            _ => const {},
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

  ComposeDraft? operator [](ComposeMode tab) =>
      ComposeDraft.read(_drafts.of(tab.name), _categories.all);

  void operator []=(ComposeMode tab, ComposeDraft draft) =>
      _commands.setDraft(tab.name, draft.toJson(_categories.all));

  void remove(ComposeMode tab) => _commands.setDraft(tab.name, null);
}

/// What [form] holds, as text to tell whether it changed since it opened
/// (D83): the entry without the ids each building gives anew, its photo
/// and what it paid for others.
String formPrint(ComposeForm form) {
  final entry = entryToJson(form.build())..remove('id');
  return jsonEncode([
    entry,
    form.receipt,
    [
      for (final (person, share) in form.lent ?? const <(String, int)>[])
        [person, share],
    ],
  ]);
}

/// What the person picked on a form put aside ([ComposeDraft.picked]).
enum DraftPick { account, category }
