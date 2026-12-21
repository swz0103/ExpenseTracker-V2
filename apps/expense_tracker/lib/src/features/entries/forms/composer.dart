import 'dart:async';

import 'package:flutter/material.dart';
import 'package:design/spacing.dart';

import 'package:design/design_system.dart';

import '../../../core/ledger/ledger.dart';
import '../../../core/navigation/nav.dart' show ComposeStart;
import '../../../core/ledger/trading.dart';
import '../../../core/platform/scan.dart';
import 'receipt_images.dart';

export '../model/compose_form.dart' show ComposeMode;
export '../../../core/navigation/nav.dart' show ComposeStart;

export 'compose_mode_look.dart';
import 'composer_state.dart';

/// A choice opened inside the sheet in place of the form, such as the
/// accounts: its title, what it shows, and how it is left without one.
final class ComposerPage {
  const ComposerPage(this.title, this.body, this.close);

  final String title;
  final Widget body;
  final VoidCallback close;
}

/// Opens the form of a new category: the categories' editor.
typedef CategoryEditor = Future<Category?> Function(
  BuildContext context, {
  required String title,
  required Category initial,
  required List<Color> colors,
  Ledger? ledger,
});

/// What the form opens of other features, handed in by `app/` so that
/// entries imports neither (rule A2, review 138 R138-4): the accounts'
/// "add an account first" and the categories' editor.
final class ComposerEditors {
  const ComposerEditors({
    required this.ensureAccount,
    required this.categoryEditor,
  });

  /// Whether the book has an account to record in, after offering to
  /// add one when it has none.
  final Future<bool> Function(BuildContext context, Ledger ledger)
  ensureAccount;

  final CategoryEditor categoryEditor;
}

/// How the composer was left, when not just closed.
enum ComposeOutcome { saved, deleted, refund }

/// Opens the composer as a bottom sheet for a new entry of [type] (filled
/// in from [draft] if given), to show and change [entry], or to refund
/// [refundOf]; [entry] opens to be changed, not looked at, with a [start].
/// A trade's fee is suggested at [brokerDiscount]. Returns
/// what happened and the entry, or null when closed.
Future<(ComposeOutcome, Entry)?> openComposer(
  BuildContext context,
  Ledger ledger, {
  required ComposerEditors editors,
  EntryType type = EntryType.expense,
  Entry? entry,
  Entry? draft,
  Entry? refundOf,
  ReceiptImages? photos,
  ScanQr? scan,
  int brokerDiscount = defaultBrokerDiscount,
  BrokerMinimums brokerMinimums = BrokerMinimums.standard,
  String? note,
  ComposeStart? start,
}) async {
  if (!await editors.ensureAccount(context, ledger) || !context.mounted) {
    return null;
  }
  // No handle (2026-12-20): the tabs start the sheet, which takes more of
  // the screen with the keypad under the form.
  return showSheet<(ComposeOutcome, Entry)>(
    context,
    handle: false,
    cap: 0.92,
    (_) => Padding(
      padding: const EdgeInsets.only(top: Space.s3),
      child: Composer(
        ledger: ledger,
        type: entry?.type ?? draft?.type ?? type,
        entry: entry,
        draft: draft,
        refundOf: refundOf ?? _original(ledger, entry),
        categoryEditor: editors.categoryEditor,
        photos: photos,
        scan: scan,
        brokerDiscount: brokerDiscount,
        brokerMinimums: brokerMinimums,
        note: note,
        start: start,
      ),
    ),
    capHeight: true,
  );
}

/// The spending a refund gives back, when [entry] is one.
Entry? _original(Ledger ledger, Entry? entry) {
  final id = entry?.refundOf;
  return id == null ? null : ledger.entries.byId(id);
}

class Composer extends StatefulWidget {
  const Composer({
    super.key,
    required this.ledger,
    required this.type,
    this.entry,
    this.draft,
    this.refundOf,
    this.photos,
    this.scan,
    this.brokerDiscount = defaultBrokerDiscount,
    this.brokerMinimums = BrokerMinimums.standard,
    required this.categoryEditor,
    this.note,
    this.start,
  });

  /// Where [entry] opens straight to be changed, if it does.
  final ComposeStart? start;

  /// What is said below the form as it opens, where a problem is said:
  /// why a record listed for review needs putting right (D153).
  final String? note;

  final Ledger ledger;
  final EntryType type;

  /// The entry being changed, if any.
  final Entry? entry;

  /// A new entry's starting values, such as a card payment.
  final Entry? draft;

  /// The spending being refunded, for a refund.
  final Entry? refundOf;

  /// The phone's receipt photos; none in the preview, which hides them.
  final ReceiptImages? photos;

  /// Reads a QR code with the camera, for a paper e-invoice; none in the
  /// preview.
  final ScanQr? scan;

  /// The broker's discount a trade's fee is suggested at, in basis points
  /// of the full fee: the preference 券商手續費折扣, for an account
  /// without its own.
  final int brokerDiscount;

  /// The broker's least fees a trade's fee is suggested at (D136).
  final BrokerMinimums brokerMinimums;

  /// Opens the form of a new category picked from the form: the
  /// categories' editor, which the form's state reaches through here.
  final CategoryEditor categoryEditor;

  @override
  State<Composer> createState() => ComposerState();
}
