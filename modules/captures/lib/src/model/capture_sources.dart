import 'mail_access.dart';
import 'notice_access.dart';

/// Whether what is heard of is booked by itself (刷卡自動入帳), where
/// nothing is left to ask of it (`sureOf`).
abstract interface class SelfBooking {
  bool get on;

  // Named so that a call tells which it does: `turn(on: true)`.
  void turn({required bool on});

  void addListener(void Function() listener);
  void removeListener(void Function() listener);
}

/// Never booked by itself, and nothing to turn on: a preview or a test.
final class NoSelfBooking implements SelfBooking {
  const NoSelfBooking();

  @override
  bool get on => false;

  @override
  void turn({required bool on}) {}

  @override
  void addListener(void Function() listener) {}

  @override
  void removeListener(void Function() listener) {}
}

/// Where 通知匣 hears of purchases from, and what is done with them before
/// the person looks: whether the phone's notices are read ([notices]) and
/// the person's mail is ([mail]), and whether the sure ones are booked by
/// themselves ([booking]). None of it, as in most tests, unless given.
final class CaptureSources {
  const CaptureSources({
    this.notices = const NoNotices(),
    this.mail = const NoMail(),
    this.booking = const NoSelfBooking(),
  });

  final NoticeAccess notices;
  final MailAccess mail;
  final SelfBooking booking;

  /// Whether this phone and build can hear of any.
  bool get offered => notices.offered || mail.offered;
}
