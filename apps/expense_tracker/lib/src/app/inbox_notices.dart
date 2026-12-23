import 'dart:convert';

import 'package:core/time/utc_days.dart';
import 'package:ledger_captures/ledger_captures.dart';
import 'package:vault/backup_security.dart';

import '../core/diagnostics/error_log.dart';
import '../core/diagnostics/error_steps.dart';
import '../core/ledger/ledger.dart';

/// What the phone wrote into the inbox while the ledger was locked, sorted:
/// the purchases its banks' notices tell of (`CardNotices.kt`), and the
/// `rest`, asked for on a notification or a widget (`applyInbox`), with
/// those that cannot be read.
({List<Capture> heard, List<InboxItem> rest}) sortInbox(List<InboxItem> items) {
  final heard = <Capture>[];
  final rest = <InboxItem>[];
  for (final item in items) {
    final notice = switch (item.plain) {
      final plain? => _notice(plain),
      null => null,
    };
    notice == null ? rest.add(item) : heard.add(captureFrom(notice));
  }
  return (heard: heard, rest: rest);
}

/// The notice [plain] holds; null when it is none.
Notice? _notice(List<int> plain) {
  try {
    if (jsonDecode(utf8.decode(plain))
        case {
          'kind': 'notice',
          'id': final String id,
          'from': final String from,
          'at': final String at,
          'text': final String text,
        }
        when id.isNotEmpty && text.isNotEmpty) {
      return Notice(id: id, from: from, at: _minute(at), text: text);
    }
  } on FormatException catch (error, stack) {
    // Left with the rest, which counts it for the person.
    ErrorLog.instance.record(ErrorSteps.inbox, error, stack);
  }
  return null;
}

/// 「2026-12-20T16:53」, the clock on the wall, in UTC as the book's days are.
DateTime _minute(String text) {
  final at = DateTime.parse(text);
  return dayOf(at).add(Duration(hours: at.hour, minutes: at.minute));
}
