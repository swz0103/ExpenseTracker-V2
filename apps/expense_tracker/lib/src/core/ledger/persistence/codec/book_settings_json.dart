import 'dart:convert';

import '../../../diagnostics/error_log.dart';
import '../../../diagnostics/error_steps.dart';
import '../../models/auto_fix.dart';
import '../../models/broker_settings.dart';
import '../record_version.dart';
import '../write_batch.dart';
import 'record_fields.dart';
import 'row_decoding.dart';

/// The shelf of the settings the book keeps (D146), by id.
const settingShelf = 'setting';

/// The id of the broker's terms on [settingShelf].
const brokerSettingId = 'broker';

/// The id on [settingShelf] of what book step 9 put right (D153).
const autoFixSettingId = 'autoFixes';

/// The id on [settingShelf] of the short names given to stocks (改簡稱).
/// A version before them lets the row be, and carries it in its backups.
const stockNamesSettingId = 'stockNames';

/// [s] as kept on [settingShelf]. The data source adds the row's version
/// and keeps any field a later version wrote (record_fields.dart).
Map<String, Object?> brokerSettingsToJson(BrokerSettings s) => {
  'discount': s.discount,
  'minimumFee': s.minimums.boardLot,
  'oddLotMinimumFee': s.minimums.oddLot,
};

/// The broker's terms kept as [json]; a field missing is the standard
/// one, and a figure out of range is held to the range. Throws a
/// [FormatException] for a field of the wrong kind.
BrokerSettings brokerSettingsFromJson(Map<String, Object?> json) {
  int? whole(String key) => switch (json[key]) {
    null => null,
    final num n when n == n.roundToDouble() => n.toInt(),
    _ => throw FormatException(key),
  };

  return BrokerSettings.standard.copyWith(
    discount: whole('discount'),
    minimumFee: whole('minimumFee'),
    oddLotFee: whole('oddLotMinimumFee'),
  );
}

/// The row to keep for [s], at [at] (ms since the epoch), with any field a
/// later version wrote in the row [kept] before it.
String brokerSettingsBody(BrokerSettings s, String? kept, int at) {
  final before = kept == null ? null : readableRecord(kept);
  final unknown = before == null ? null : unknownFields(settingShelf, before);
  return jsonEncode({
    ...?unknown,
    ...brokerSettingsToJson(s),
    '_v': recordVersion,
    '_at': at,
  });
}

/// The broker's terms kept as [body]; null when none are, or when they
/// cannot be read (noted), so the standard ones are used.
BrokerSettings? brokerSettingsKept(String? body) {
  final json = body == null ? null : readableRecord(body);
  if (json == null) return null;
  try {
    return brokerSettingsFromJson(json);
  } on FormatException catch (error, stack) {
    ErrorLog.instance.record(ErrorSteps.bookOpen, error, stack);
    return null;
  }
}

/// [fixes] as the row of [autoFixSettingId] keeps them; `seen` written
/// only of a fix seen (D161), so a version before it reads the row as it
/// did.
String autoFixesBody(List<AutoFix> fixes) => jsonEncode({
  'id': autoFixSettingId,
  'fixes': [
    for (final f in fixes)
      {
        'entry': f.entry,
        'kind': f.kind.name,
        'on': f.on.toIso8601String().substring(0, 10),
        'made': ?f.made,
        'from': ?f.from,
        if (f.seen) 'seen': true,
      },
  ],
  '_v': recordVersion,
});

/// What the row [body] of [autoFixSettingId] keeps; none for no row, and
/// a fix that cannot be read is left out. A fix kept before D161, or by a
/// version without 看過了, is not seen.
List<AutoFix> autoFixesKept(String? body) {
  if (body == null) return const [];
  final json = readableRecord(body);
  final fixes = json?['fixes'];
  if (fixes is! List) return const [];
  return [
    for (final f in fixes)
      if (f case {
        'entry': final String entry,
        'kind': final String kind,
        'on': final String on,
      })
        if (AutoFixKind.values.asNameMap()[kind] case final k?)
          if (DateTime.tryParse('${on}T00:00:00Z') case final day?)
            AutoFix(
              entry: entry,
              kind: k,
              on: day,
              made: _textOrNull(f['made']),
              from: _textOrNull(f['from']),
              seen: f['seen'] == true,
            ),
  ];
}

/// [names], by code, as the row of [stockNamesSettingId] keeps them.
String stockNamesBody(Map<String, String> names) => jsonEncode({
  'id': stockNamesSettingId,
  'names': names,
  '_v': recordVersion,
});

/// The names the row [body] of [stockNamesSettingId] keeps, by code; none
/// for no row, and one that is no name is left out.
Map<String, String> stockNamesKept(String? body) => {
  if (body != null)
    if (readableRecord(body)?['names'] case final Map<String, Object?> names)
      for (final MapEntry(key: code, value: name) in names.entries)
        if (name is String && name.isNotEmpty) code: name,
};

/// [value] when it is text, else null.
String? _textOrNull(Object? value) => value is String ? value : null;

/// The row [body] of [autoFixSettingId] with each fix that is one of
/// [seen] kept seen (D161); the others as they were, a fix seen stays
/// seen. Read off the row as kept, not the ledger's copy, so a fix written
/// since by a book step is not lost. Each found by its [AutoFix.key],
/// once, however many are kept (review 117, R117-1).
String autoFixesSeenBody(String? body, List<AutoFix> seen) {
  final keys = {for (final f in seen) f.key};
  return autoFixesBody([
    for (final f in autoFixesKept(body)) keys.contains(f.key) ? f.asSeen : f,
  ]);
}

/// The rows of [settingShelf] [batch] changes, by id, each made from the
/// row kept before it (null for none), at [at] (ms since the epoch): the
/// broker's terms (D146), the fixes the person said 看過了 of (D161), and
/// the short names given to stocks.
List<(String, String Function(String? kept))> settingRowsOf(
  WriteBatch batch,
  int at,
) => [
  if (batch.broker case final broker?)
    (brokerSettingId, (kept) => brokerSettingsBody(broker, kept, at)),
  if (batch.seenFixes case final seen when seen.isNotEmpty)
    (autoFixSettingId, (kept) => autoFixesSeenBody(kept, seen)),
  if (batch.stockNames case final names?)
    (stockNamesSettingId, (_) => stockNamesBody(names)),
];
