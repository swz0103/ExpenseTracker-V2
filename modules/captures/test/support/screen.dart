import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/ledger_captures.dart';
import 'package:ledger_captures/src/feature/captures_looks.dart';
import 'package:ledger_entries/model.dart';
import 'package:shell/book.dart';

import 'fake_book.dart' hide today;

export 'fake_book.dart' hide today;

/// The page's frame over [book]: amounts shown or not, and what was asked
/// of it.
final class FakeFrame implements BookView, BookEdits, ShellNav {
  FakeFrame(this.book);

  final FakeBook book;

  @override
  bool amountsHidden = false;

  /// What was asked of the frame, in turn.
  final List<String> asked = [];

  /// What 記一筆 was opened with.
  Entry? composed;

  @override
  DateTime get today => book.today;

  @override
  Listenable watch(Set<BookTopic> topics) => book;

  @override
  BookAccount account(String id) {
    final card = book.payers.singleWhere((c) => c.id == id);
    return BookAccount(
      id: id,
      name: card.name,
      kind: AccountKind.card,
      currency: homeCode,
    );
  }

  @override
  void back() => asked.add('back');

  @override
  void open(PageKey page, {String? id}) => asked.add('open ${page.value}');

  @override
  void showEntry(Entry entry) => asked.add('show ${entry.id}');

  @override
  Future<void> compose({required EntryType type, Entry? draft}) async =>
      composed = draft;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// What the pages are given over [book]. [picked] is the card chosen when
/// one is asked for, [stock] the stock, [refused] whether the book refuses
/// every change.
CapturesScope scopeOf(
  FakeBook book, {
  FakeFrame? frame,
  NoticeAccess access = const NoNotices(),
  MailAccess mail = const NoMail(),
  String? picked,
  String? stock,
  List<String>? asked,
  bool refused = false,
}) {
  final given = frame ?? FakeFrame(book);
  return CapturesScope(
    PageContext(book: given, edits: given, nav: given),
    book,
    CapturesLooks(
      categoryLook: (_, _) => (Glyph.food, AppColors.goldText),
      cardLook: (_, _) => (Glyph.card, AppColors.negative),
      pickCard: (_, _, {required title, required skip, required digits}) async {
        asked?.add('$title / $skip / $digits');
        return picked;
      },
      pickPayer:
          (_, _, {required title, required selected, required among}) async {
            asked?.add('$title / $selected / ${among.map((a) => a.name)}');
            return picked;
          },
      pickStock: (_, _, {required title}) async {
        asked?.add('stock $title');
        return stock;
      },
      refusalShown: (_, command) {
        if (refused) return false;
        command();
        return true;
      },
    ),
    sources: CaptureSources(notices: access, mail: mail),
  );
}

/// [child] on a screen of 360 dp, tall enough for the whole of it.
Future<void> onScreen(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(1080, 3600);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: appTheme(),
      home: Scaffold(body: SafeArea(child: child)),
    ),
  );
  await tester.pumpAndSettle();
}

/// The tick of the capture [id].
Finder tickOf(String id) => find.byKey(ValueKey('capture-tick:$id'));
