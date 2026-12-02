import 'package:design/glyphs.dart';
import 'package:domain/credit_cards.dart' show CardBillStatus;
import 'package:flutter/widgets.dart';
import 'package:ledger_entries/model.dart' show Entry;
import 'package:shell/book.dart';

/// What the app draws and asks for on a card's page: a category's icon,
/// an account's action tile, a row of an entry, the words of where a
/// statement stands (the one look 我的帳戶 and the overview show too),
/// the day picker, how a refusal is told, and the account's form.
final class CardsLooks {
  const CardsLooks({
    required this.glyphOf,
    required this.action,
    required this.entryRow,
    required this.billWords,
    required this.pickDate,
    required this.refusalShown,
    required this.editAccount,
  });

  /// The glyph of a category's icon name.
  final Glyph Function(String icon) glyphOf;

  /// One of an account's actions under its figure, as on every account's
  /// page.
  final Widget Function({
    required Glyph icon,
    required String label,
    required VoidCallback onTap,
  })
  action;

  /// A row of an entry, opened with `onOpen`, over the page's book.
  final Widget Function(
    BookView book,
    Entry entry, {
    required void Function(Entry) onOpen,
    required bool divider,
  })
  entryRow;

  /// Where a statement stands, in words, with the day it is put off to
  /// when its due day is a day off.
  final String Function(CardBillStatus status, {String? postponed}) billWords;

  /// A day picked from `earliest` to `latest`, the `marked` days shown;
  /// null when closed.
  final Future<DateTime?> Function(
    BuildContext context, {
    required String title,
    required DateTime selected,
    DateTime? earliest,
    required DateTime latest,
    Set<DateTime> marked,
  })
  pickDate;

  /// Runs `command`, telling the person why when the book refuses it;
  /// true when it ran.
  final bool Function(BuildContext context, void Function() command)
  refusalShown;

  /// Opens the form of the account `id`; true when it was deleted or
  /// archived there.
  final Future<bool> Function(BuildContext context, BookView book, String id)
  editAccount;
}
