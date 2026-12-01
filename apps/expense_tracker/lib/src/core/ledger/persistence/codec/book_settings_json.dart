import 'dart:convert';

import '../../../diagnostics/error_log.dart';
import '../../../diagnostics/error_steps.dart';
import '../../models/broker_settings.dart';
import '../record_version.dart';
import 'record_fields.dart';
import 'row_decoding.dart';

/// The shelf of the settings the book keeps (D146), by id.
const settingShelf = 'setting';

/// The id of the broker's terms on [settingShelf].
const brokerSettingId = 'broker';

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
  } on FormatException catch (error) {
    ErrorLog.instance.record(ErrorSteps.bookOpen, error);
    return null;
  }
}
