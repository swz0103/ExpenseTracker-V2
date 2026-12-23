import 'package:ledger_captures/ledger_captures.dart';

import '../core/ledger/ledger.dart';
import '../core/platform/distribution.dart';
import '../features/captures/model/mail_feed.dart';
import '../features/captures/model/notice_feed.dart';
import '../features/captures/model/self_booked.dart';
import 'android/notice_adapter.dart';
import 'capture_intake.dart';
import 'mail_book.dart';
import 'saved_choices.dart';

/// What runs beside an open ledger for 通知匣 (自動帶入): whether the
/// phone's notices are read, the person's mail, and what is done with the
/// purchases either tells of. Off Android nothing is read.
final class CaptureServices {
  CaptureServices(
    SavedChoices choices, {
    required bool android,
    required Ledger? Function() ledger,
    required this._told,
  }) : _intake = CaptureIntake(choices.captures),
       _notices = android ? NoticeFeed(const AndroidNoticePort()) : null {
    // The person's mail is theirs alone to read, so not in the build that
    // Google Play gives to others (D213).
    _mail = android && canSelfUpdate
        ? androidMailFeed(choices, ledger, take: _intake.take, told: _told)
        : null;
  }

  final CaptureIntake _intake;
  final NoticeFeed? _notices;
  late final MailFeed? _mail;

  /// Tells the person what was booked by itself, once.
  final void Function(SelfBooked booked) _told;

  /// Where 通知匣 hears of purchases from, as its pages ask.
  late final sources = CaptureSources(
    notices: _notices ?? const NoNotices(),
    mail: _mail ?? const NoMail(),
    booking: _intake,
  );

  /// Keeps the purchases [heard] of in [ledger], as the inbox is read;
  /// what was booked by itself, or null.
  SelfBooked? take(Ledger ledger, List<Capture> heard) =>
      _intake.take(ledger, heard);

  /// Asks the phone again whether its notices are read, which only its own
  /// settings change, away from the app; and reads the mails that came.
  Future<void> refresh() async {
    await _notices?.refresh();
    await _mail?.refresh();
  }

  void dispose() {
    _notices?.dispose();
    _mail?.dispose();
  }
}
