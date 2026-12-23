import 'package:core/time/utc_days.dart';

import '../../../core/formatting/json_fields.dart';
import '../../../core/platform/saved_state.dart';

/// The part of [MailSettings] to follow.
enum MailTopic {
  /// Whether the person's Gmail is read, and from which day on.
  reading,
}

/// Whether the person's Gmail is read (從 Gmail 帶入), kept on this phone in
/// a file of its own (`StateFolder`): the leave is this phone's, so a
/// restored book does not turn it on on another. What was read is in the
/// book.
final class MailSettings extends SavedState<MailTopic> {
  /// Kept in memory only, as in the preview and most tests, until kept in
  /// its file (`StateFolder.keep`).
  MailSettings() : super(MailTopic.values);

  static const savedAs = StatePart('mail', keys: ['mailSince', 'mailReadOn']);

  DateTime? _since;
  DateTime? _readOn;

  @override
  StatePart get part => savedAs;

  @override
  void readPlain(JsonFields json) {
    _since = _day(json.text('mailSince'));
    _readOn = _day(json.text('mailReadOn'));
  }

  /// The day [text] says; null for none, which leaves the reading off.
  static DateTime? _day(String? text) => switch (text) {
    final text? => switch (DateTime.tryParse(text)) {
      final day? => dayOf(day),
      null => null,
    },
    null => null,
  };

  static String? _text(DateTime? day) =>
      day?.toIso8601String().substring(0, 'yyyy-mm-dd'.length);

  @override
  Map<String, Object?> get plainFields => {
    'mailSince': ?_text(_since),
    'mailReadOn': ?_text(_readOn),
  };

  @override
  List<Object?> of(MailTopic topic) => switch (topic) {
    MailTopic.reading => [_since],
  };

  /// The first day whose mails are read; null while none are.
  DateTime? get since => _since;

  /// The day the mails were last all read; null when they never were.
  DateTime? get readOn => _readOn;

  /// Reads the mails from the day [since] on; one already set stays.
  void turnOn(DateTime since) => change(() => _since ??= since);

  void turnOff() => change(() {
    _since = null;
    _readOn = null;
  });

  /// Notes that every mail that came before [day] was read.
  void readUpTo(DateTime day) => change(() => _readOn = day);
}
