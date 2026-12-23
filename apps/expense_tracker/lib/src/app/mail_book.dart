import '../core/ledger/ledger.dart';
import '../features/captures/model/mail_feed.dart';
import '../features/captures/model/self_booked.dart';
import 'android/mail_adapter.dart';
import 'saved_choices.dart';

/// Keeps the purchases [heard] of in [ledger]; what was booked of them by
/// itself, or null.
typedef TakeHeard = SelfBooked? Function(Ledger ledger, List<Capture> heard);

/// The person's Gmail read into the open [ledger] by [take], as [choices]
/// say; [told] what was booked by itself. The leave it uses is the one the
/// backups on Drive use.
MailFeed androidMailFeed(
  SavedChoices choices,
  Ledger? Function() ledger, {
  required TakeHeard take,
  required void Function(SelfBooked booked) told,
}) => MailFeed(
  choices.mail,
  androidMailBox(),
  book: () => mailBookOf(ledger(), take),
  told: told,
  leaveShared: () => choices.backup.driveLinked,
);

/// What the reading of the person's mail takes of [open], the ledger,
/// which keeps what it tells of by [take]; null before there is one.
MailBook? mailBookOf(Ledger? open, TakeHeard take) => open == null
    ? null
    : (
        today: open.today,
        captures: open.captures,
        take: (heard) => take(open, heard),
      );
