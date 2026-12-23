import 'package:ledger_entries/model.dart' show homeCode;
import 'package:ledger_entries/model/capture.dart';
import 'package:ledger_entries/rules.dart' show captureIssues;

import '../model/words.dart';

/// A notice as the phone showed it: which app it is [from], when it came
/// ([at], the clock on the wall, in UTC as every day of the book is) and
/// its [text]. Its [id] is the same for the same words of the same app.
final class Notice {
  const Notice({
    required this.id,
    required this.from,
    required this.at,
    required this.text,
  });

  final String id;
  final String from;
  final DateTime at;
  final String text;
}

/// The apps whose notices are read, each with how: a bank is added once
/// there is a sample of its notices (docs/ui-redesign/auto-import-samples.md).
enum NoticeReader {
  cathay(
    'com.cathaybk.mymobibank.android',
    NoticeWords.cathayMark,
    CaptureWords.cathay,
    _cathay,
  );

  const NoticeReader(this.app, this.mark, this.label, this._read);

  /// The app's package on Android.
  final String app;

  /// What the notice of a card purchase carries: the phone keeps no other
  /// (`CardNotices.kt`).
  final String mark;

  /// Where a purchase heard of through it is said to come from.
  final String label;

  final Capture? Function(Notice notice, CaptureSource source) _read;

  static NoticeReader? of(String app) =>
      values.where((r) => r.app == app).firstOrNull;
}

/// What a source called [from] (`CaptureSource.from`) is told as.
String sourceLabel(String from) =>
    NoticeReader.values.asNameMap()[from]?.label ?? CaptureWords.otherSource;

/// The purchase [notice] tells of. One in words its reader does not know,
/// such as a foreign amount or a refund, is not guessed at: it is kept as
/// it was written ([Capture.text]) for the person to read.
Capture captureFrom(Notice notice) {
  final reader = NoticeReader.of(notice.from);
  final source = CaptureSource(notice.id, reader?.name ?? notice.from);
  final read = reader?._read(notice, source);
  return read != null && captureIssues(read, currency: homeCode).isEmpty
      ? read
      : Capture(
          id: notice.id,
          amount: 0,
          at: notice.at,
          merchant: '',
          text: notice.text,
          sources: [source],
        );
}

final _cathayShape = RegExp(NoticeWords.cathay);

Capture? _cathay(Notice notice, CaptureSource source) {
  final match = _cathayShape.firstMatch(notice.text.trim());
  if (match == null) return null;
  final amount = int.tryParse(match[1]!.replaceAll(',', ''));
  final at = _minute([for (var i = 3; i <= 7; i++) int.parse(match[i]!)]);
  if (amount == null || at == null) return null;
  final digits = match[2]!;
  return Capture(
    id: notice.id,
    amount: amount,
    at: at,
    merchant: match[8]!,
    lastFour: _four.hasMatch(digits) ? digits : null,
    sources: [source],
  );
}

final _four = RegExp(r'^[0-9]{4}$');

/// The minute of [parts] (year, month, day, hour, minute); null when the
/// calendar or the clock has none such: a day past its month's end moves
/// the month, an hour or a minute past its end the hour.
DateTime? _minute(List<int> parts) {
  final [year, month, day, hour, minute] = parts;
  final at = DateTime.utc(year, month, day, hour, minute);
  return at.month == month && at.hour == hour ? at : null;
}
