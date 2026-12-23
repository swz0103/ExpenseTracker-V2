import '../core/ledger/ledger.dart';
import '../features/captures/model/mail_feed.dart';
import 'android/mail_adapter.dart';
import 'saved_choices.dart';

/// The person's Gmail read into the open [ledger], as [choices] say; the
/// leave it uses is the one the backups on Drive use.
MailFeed androidMailFeed(SavedChoices choices, Ledger? Function() ledger) =>
    MailFeed(
      choices.mail,
      androidMailBox(),
      book: () => mailBookOf(ledger()),
      leaveShared: () => choices.backup.driveLinked,
    );

/// What the reading of the person's mail takes of [open], the ledger; null
/// before there is one.
MailBook? mailBookOf(Ledger? open) => open == null
    ? null
    : (
        today: open.today,
        captures: open.captures,
        take: open.captureCommands.hear,
      );
