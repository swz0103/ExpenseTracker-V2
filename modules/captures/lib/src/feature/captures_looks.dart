import 'package:design/display/amount.dart';
import 'package:design/display/shown.dart';
import 'package:design/feedback.dart';
import 'package:design/glyphs.dart';
import 'package:flutter/material.dart';
import 'package:shell/book.dart';

import '../model/capture_sources.dart';
import '../model/captures_book.dart';
import '../model/mail_access.dart';
import '../model/notice_access.dart';

/// Tells what [add] and [remove] have told: the listeners of a model,
/// which knows no Flutter to be a [Listenable] in.
Listenable changesOf(
  void Function(VoidCallback listener) add,
  void Function(VoidCallback listener) remove,
) => _Changes(add, remove);

final class _Changes implements Listenable {
  const _Changes(this._add, this._remove);

  final void Function(VoidCallback listener) _add;
  final void Function(VoidCallback listener) _remove;

  @override
  void addListener(VoidCallback listener) => _add(listener);

  @override
  void removeListener(VoidCallback listener) => _remove(listener);
}

/// The captures module's pages.
abstract final class CapturesPages {
  /// 通知匣.
  static const captures = PageKey('captures.captures');

  /// 處理過的.
  static const done = PageKey('captures.done');
}

/// What the app draws and asks for 通知匣: how a category and a card look,
/// a card picked among the book's, and a change the book may refuse.
final class CapturesLooks {
  const CapturesLooks({
    required this.categoryLook,
    required this.cardLook,
    required this.pickCard,
    required this.pickPayer,
    required this.pickStock,
    required this.refusalShown,
  });

  /// The icon and colour of the category of a name.
  final (Glyph, Color) Function(BookView book, String category) categoryLook;

  /// The icon and colour of the card of an id.
  final (Glyph, Color) Function(BookView book, String card) cardLook;

  /// Asks which card ends in `digits`, under `title`, or none of them, said
  /// as `skip`: the card's id, [CaptureCard.none], or null when closed.
  final Future<String?> Function(
    BuildContext context,
    BookView book, {
    required String title,
    required String skip,
    required String digits,
  })
  pickCard;

  /// Asks which of `among` pays, under `title`, `selected` marked: its id,
  /// or null when closed.
  final Future<String?> Function(
    BuildContext context,
    BookView book, {
    required String title,
    required String? selected,
    required List<CaptureCard> among,
  })
  pickPayer;

  /// Asks which stock it is that a statement calls `title`: its code, or
  /// null when closed.
  final Future<String?> Function(
    BuildContext context,
    PageContext page, {
    required String title,
  })
  pickStock;

  /// Runs `command`; when the book refuses it, says why and returns
  /// false.
  final bool Function(BuildContext context, void Function() command)
  refusalShown;
}

/// One page of 通知匣 as it is given: the book and frame ([page]), what
/// waits in that book ([book]), where that is heard of ([sources]) and
/// what the app draws for it ([looks]).
final class CapturesScope {
  const CapturesScope(
    this.page,
    this.book,
    this.looks, {
    required this.sources,
  });

  final PageContext page;
  final CapturesBook book;
  final CaptureSources sources;
  final CapturesLooks looks;

  NoticeAccess get access => sources.notices;
  MailAccess get mail => sources.mail;

  ShellNav get nav => page.nav;

  bool get _hidden => page.book.amountsHidden;

  /// [value] spent as it is written, dots while amounts are hidden.
  String spent(int value) =>
      shownAmount(value, sense: AmountSense.spending, hidden: _hidden);

  /// [value] as it is written, dots while amounts are hidden.
  String money(int value) => shownAmount(value, hidden: _hidden);

  /// What is written of a trade in shares, dots while amounts are hidden.
  Shown get shown => Shown(_hidden);

  /// [value] spent as a screen reader says it.
  String spoken(int value) =>
      spokenAmount(value, sense: AmountSense.spending, hidden: _hidden);

  /// A message that could not be read as it is written, and as a screen
  /// reader says it: no figure of it while amounts are hidden.
  String message(String text) => Shown(_hidden).othersWords(text);
  String spokenMessage(String text) => Shown(_hidden).spokenOthersWords(text);

  /// Tells when what the pages show changes.
  Listenable get changes => Listenable.merge([
    page.book.watch(const {
      BookTopic.captures,
      BookTopic.entries,
      BookTopic.accounts,
      BookTopic.categories,
    }),
    changesOf(access.addListener, access.removeListener),
    changesOf(mail.addListener, mail.removeListener),
  ]);

  /// Makes [change], one that can be taken back, and tells it as [done]
  /// with 復原; a change the book refuses, here or on 復原, is said
  /// instead. Whether it went through.
  bool tell(
    BuildContext context,
    String done,
    VoidCallback? Function() change,
  ) {
    VoidCallback? undo;
    final went = looks.refusalShown(context, () => undo = change());
    final back = undo;
    if (!went || back == null) return false;
    // The page may be gone by then; the note is still there.
    final messenger = ScaffoldMessenger.of(context);
    showUndo(
      context,
      done,
      () => looks.refusalShown(
        context.mounted ? context : messenger.context,
        back,
      ),
    );
    return true;
  }
}
