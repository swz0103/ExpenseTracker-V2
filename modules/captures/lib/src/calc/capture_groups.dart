import 'capture_draft.dart';
import '../model/captures_book.dart';

/// What waits on one card, as 通知匣 shows it: on [card], or on one the
/// book does not know, by its [digits] (none when the message named no
/// card); the e-invoices ([invoices]), paid from [card] once that is said;
/// or what could not be read ([unread]).
final class CaptureGroup {
  const CaptureGroup(
    this.drafts, {
    this.card,
    this.digits,
    this.invoices = false,
    this.unread = false,
  });

  final List<CaptureDraft> drafts;
  final CaptureCard? card;
  final String? digits;
  final bool invoices;
  final bool unread;

  Iterable<String> get ids => drafts.map((d) => d.capture.id);
}

/// [drafts] a card at a time, the card spent on last first; then the cards
/// the book does not know, the e-invoices, then what could not be read.
List<CaptureGroup> groupsOf(List<CaptureDraft> drafts) {
  final known = <String, List<CaptureDraft>>{};
  final strange = <String?, List<CaptureDraft>>{};
  final invoices = <CaptureDraft>[];
  final unread = <CaptureDraft>[];
  for (final draft in drafts) {
    final card = draft.card;
    final group = draft.capture.text != null
        ? unread
        : draft.capture.invoice != null
        ? invoices
        : card != null
        ? known[card.id] ??= []
        : strange[draft.capture.lastFour] ??= [];
    group.add(draft);
  }
  return [
    for (final group in known.values)
      CaptureGroup(group, card: group.first.card),
    for (final MapEntry(key: digits, value: group) in strange.entries)
      CaptureGroup(group, digits: digits),
    if (invoices.isNotEmpty)
      CaptureGroup(invoices, card: invoices.first.card, invoices: true),
    if (unread.isNotEmpty) CaptureGroup(unread, unread: true),
  ];
}
