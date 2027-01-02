import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kernel/kernel.dart';
import 'package:ledger_captures/feature.dart';
import 'package:ledger_captures/ledger_captures.dart';
import 'package:ledger_captures/src/feature/access_card.dart';
import 'package:ledger_captures/src/feature/captures_page.dart';
import 'package:ledger_captures/src/feature/done_page.dart';
import 'package:shell/points.dart';

import '../support/screen.dart';

void main() {
  testWidgets('it adds its two pages and its cards of 設定, each over the book '
      'it is given', (tester) async {
    final contributions = Contributions();
    final book = FakeBook([captureOf('a')]);
    final frame = FakeFrame(book);
    final given = <BookView>[];
    CapturesModule.install(
      contributions,
      ModuleHost(),
      reads: (view, _) {
        given.add(view);
        return book;
      },
      sources: (view) {
        given.add(view);
        return CaptureSources(notices: FakeAccess(), mail: FakeMail());
      },
      looks: scopeOf(book).looks,
    );
    final context = PageContext(book: frame, edits: frame, nav: frame);
    Future<void> show(Widget Function(BuildContext, PageContext) build) =>
        onScreen(tester, Builder(builder: (inside) => build(inside, context)));

    final [waiting, done] = contributions.of(ShellPoints.pages);
    expect((waiting.key, waiting.parent), (CapturesPages.captures, null));
    expect(
      (done.key, done.parent),
      (CapturesPages.done, CapturesPages.captures),
    );
    await show(waiting.build);
    expect(find.byType(CapturesPage), findsOneWidget);
    await show(done.build);
    expect(find.byType(CapturesDonePage), findsOneWidget);

    final [card, mail, booking] = contributions.of(ShellPoints.settings);
    expect((card.page, card.key), (CapturesModule.settingsPage, 'captures'));
    expect(card.topics, AccessCard.topics);
    await show(card.build);
    expect(find.byType(AccessCard), findsOneWidget);
    expect(mail.page, CapturesModule.settingsPage);
    expect(mail.order, greaterThan(card.order));
    expect(mail.topics, MailCard.topics);
    await show(mail.build);
    expect(find.byType(MailCard), findsOneWidget);
    expect(booking.page, CapturesModule.settingsPage);
    expect(booking.order, greaterThan(mail.order));
    expect(booking.topics, SelfBookingCard.topics);
    await show(booking.build);
    expect(find.byType(SelfBookingCard), findsOneWidget);
    expect(given, everyElement(frame));
  });
}
