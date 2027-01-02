/// Checks that what is half typed in 記一筆 outlives the phone closing the
/// app, or the lock taking the sheet away: whatever was typed, on every
/// tab, is there the next time, and nothing else is; left on purpose, the
/// book keeps what it did before.
library;

import 'package:design/keys.dart';
import 'package:design/words/words.dart';
import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/entries/forms/compose_widgets.dart'
    show AmountHero;
import 'package:expense_tracker/src/features/entries/forms/composer.dart';
import 'package:expense_tracker/src/features/entries/forms/composer_state.dart';
import 'package:expense_tracker/src/features/entries/model/compose_form.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/compose_sheet.dart';
import '../../../support/places.dart';

void main() {
  late Ledger ledger;
  setUp(() => ledger = demoLedger());

  ComposerState state(WidgetTester tester) =>
      tester.state<ComposerState>(find.byType(Composer));
  ComposeForm form(WidgetTester tester) => state(tester).form;
  Finder inHero(String words) =>
      find.descendant(of: find.byType(AmountHero), matching: find.text(words));

  void leave(WidgetTester tester) {
    for (final next in const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(next);
    }
  }

  void comeBack(WidgetTester tester) {
    for (final next in const [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(next);
    }
  }

  /// The app closed by the phone while away, or the book locked; 記一筆
  /// opened again after it, on the tab of [type].
  Future<void> reopened(
    WidgetTester tester, {
    EntryType type = EntryType.expense,
  }) async {
    leave(tester);
    await tester.pumpWidget(const SizedBox.shrink());
    comeBack(tester);
    await openSheet(tester, ledger, type: type);
  }

  Future<void> note(WidgetTester tester, String words) async {
    state(tester).note.text = words;
    await tester.pumpAndSettle();
  }

  Future<void> cancel(WidgetTester tester, {required bool asked}) async {
    await tester.tap(find.byKey(Keys.cancelEdit));
    await tester.pumpAndSettle();
    expect(find.text(Words.discardAsk), asked ? findsOneWidget : findsNothing);
    if (!asked) return;
    await tester.tap(find.byKey(Keys.confirm));
    await tester.pumpAndSettle();
  }

  group('closed while away', () {
    testWidgets('a note with no amount yet is there again', (tester) async {
      await openSheet(tester, ledger);
      await note(tester, '等對方報價');
      form(tester).toggleTag('旅遊');
      await reopened(tester);
      expect(form(tester).note, '等對方報價');
      expect(form(tester).tags, ['旅遊']);
    });

    testWidgets('a category or an account picked alone is there again', (
      tester,
    ) async {
      await openSheet(tester, ledger);
      await go(tester, ['全部', '購物休閒', '付款帳戶：隨身現金']);
      await reopened(tester);
      expect((form(tester).category, form(tester).account), ('購物休閒', 'cash'));
    });

    testWidgets('every tab written in is there again, each on its own', (
      tester,
    ) async {
      await openSheet(tester, ledger);
      await pressPad(tester, '7 7');
      await go(tester, ['^收入']);
      await pressPad(tester, '5');
      await go(tester, ['^轉帳']);
      await reopened(tester);
      expect(form(tester).amount, 77);
      await go(tester, ['^收入']);
      expect(form(tester).amount, 5);
      // Nothing was typed there: no dot, and a fresh form.
      expect(ledger.drafts.of('transfer'), isNull);
    });

    testWidgets('shares without a price yet are there again', (tester) async {
      await openSheet(tester, ledger, type: EntryType.buy);
      await pressPad(tester, '1 0 0 0');
      await reopened(tester, type: EntryType.buy);
      expect((form(tester).shares, form(tester).amount), (1000, 0));
    });

    testWidgets('a price without shares yet is there again', (tester) async {
      await openSheet(tester, ledger, type: EntryType.buy);
      await go(tester, ['成交價']);
      await pressPad(tester, '6 1 2 . 5');
      await reopened(tester, type: EntryType.buy);
      expect((form(tester).shares, form(tester).price), (0, 612.5));
      // The amount follows once the shares are typed: 2 × 612.5.
      await pressPad(tester, '2');
      expect(form(tester).amount, 1225);
    });

    testWidgets('a split with one part so far is there again', (tester) async {
      await openSheet(tester, ledger);
      await pressPad(tester, '3 0 0');
      await go(tester, ['拆分']);
      final parts = form(tester).parts;
      expect(parts, hasLength(1));
      await reopened(tester);
      expect(form(tester).parts, parts);
    });

    testWidgets('a sum that is no amount is there again, still no amount, and '
        'can be gone on with', (tester) async {
      await openSheet(tester, ledger);
      await pressPad(tester, '1 2 − 2 0');
      await reopened(tester);
      expect(form(tester).amount, 0);
      expect(inHero('12−20'), findsOneWidget);
      expect(find.text('金額不能小於 0'), findsOneWidget);
      // 12 − 20 + 50.
      await pressPad(tester, '+ 5 0');
      expect(form(tester).amount, 42);
    });

    testWidgets('a sum half typed is gone on with', (tester) async {
      await openSheet(tester, ledger);
      await pressPad(tester, '1 2 0 +');
      await reopened(tester);
      expect(inHero('120+'), findsOneWidget);
      await pressPad(tester, '3 5');
      expect(form(tester).amount, 155);
    });

    testWidgets('a form nothing was typed in leaves nothing, filled in from '
        'the start or not', (tester) async {
      await openSheet(tester, ledger);
      await reopened(tester);
      await openSheet(tester, ledger, draft: _coffee);
      await reopened(tester);
      for (final tab in ComposeMode.values) {
        expect(ledger.drafts.of(tab.name), isNull, reason: tab.name);
      }
    });

    testWidgets('a form put aside before, which this one did not start from, '
        'waits under it', (tester) async {
      await openSheet(tester, ledger);
      await pressPad(tester, '4 2');
      await tester.tap(find.byKey(Keys.discard));
      await tester.pumpAndSettle();
      // Opened filled in, as from an account's page, and typed in.
      await openSheet(tester, ledger, draft: _coffee);
      await pressPad(tester, '0');
      expect(form(tester).amount, 650);
      await reopened(tester);
      expect(form(tester).amount, 650);
      await pressSave(tester);
      await openSheet(tester, ledger);
      expect(form(tester).amount, 42);
      await pressSave(tester);
      await openSheet(tester, ledger);
      expect(form(tester).amount, 0);
      expect(ledger.drafts.of('expense'), isNull);
    });
  });

  group('back in time', () {
    testWidgets('it stays kept until the form is left, as the book may still '
        'lock', (tester) async {
      await openSheet(tester, ledger);
      await pressPad(tester, '7 7');
      leave(tester);
      comeBack(tester);
      await tester.pumpAndSettle();
      // The lock takes the sheet away: no one left it.
      await tester.pumpWidget(const SizedBox.shrink());
      await openSheet(tester, ledger);
      expect(form(tester).amount, 77);
    });

    testWidgets('left with 捨棄, nothing of it is kept', (tester) async {
      await openSheet(tester, ledger);
      await pressPad(tester, '7 7');
      await go(tester, ['^收入']);
      await pressPad(tester, '5');
      leave(tester);
      comeBack(tester);
      await cancel(tester, asked: true);
      expect(ledger.drafts.of('expense'), isNull);
      expect(ledger.drafts.of('income'), isNull);
    });

    testWidgets('left with 捨棄, the form put aside before is as it was', (
      tester,
    ) async {
      await openSheet(tester, ledger);
      await pressPad(tester, '4 2');
      await tester.tap(find.byKey(Keys.discard));
      await tester.pumpAndSettle();
      final aside = ledger.drafts.of('expense');
      await openSheet(tester, ledger);
      await pressPad(tester, '0');
      leave(tester);
      expect(ledger.drafts.of('expense'), isNot(aside));
      comeBack(tester);
      await cancel(tester, asked: true);
      expect(ledger.drafts.of('expense'), aside);
    });

    testWidgets('kept as an entry, it is not kept as a form too', (
      tester,
    ) async {
      await openSheet(tester, ledger);
      await pressPad(tester, '7 7');
      leave(tester);
      comeBack(tester);
      final before = ledger.entries.length;
      await pressSave(tester);
      expect(ledger.entries.all.skip(before).single.amount, 77);
      expect(ledger.drafts.of('expense'), isNull);
    });

    testWidgets('a second time away keeps the form as it is then', (
      tester,
    ) async {
      await openSheet(tester, ledger);
      await pressPad(tester, '7');
      leave(tester);
      comeBack(tester);
      await pressPad(tester, '8');
      await reopened(tester);
      expect(form(tester).amount, 78);
    });

    testWidgets('a second time away with all of it cleared keeps nothing', (
      tester,
    ) async {
      await openSheet(tester, ledger);
      await pressPad(tester, '7');
      leave(tester);
      comeBack(tester);
      await pressPad(tester, '⌫');
      leave(tester);
      expect(ledger.drafts.of('expense'), isNull);
      comeBack(tester);
    });

    testWidgets('a sum that is no amount is asked about before it goes', (
      tester,
    ) async {
      await openSheet(tester, ledger);
      await pressPad(tester, '1 2 − 2 0');
      await cancel(tester, asked: true);
      expect(find.byType(Composer), findsNothing);
      expect(ledger.drafts.of('expense'), isNull);
    });
  });

  testWidgets('going back to a tab opened filled in, a form put aside there '
      'before stays put aside', (tester) async {
    await openSheet(tester, ledger);
    await pressPad(tester, '4 2');
    await tester.tap(find.byKey(Keys.discard));
    await tester.pumpAndSettle();
    await openSheet(tester, ledger, draft: _coffee);
    await pressPad(tester, '0');
    await go(tester, ['^收入', '^支出']);
    expect(form(tester).amount, 650);
    await pressSave(tester);
    await openSheet(tester, ledger);
    expect(form(tester).amount, 42);
  });

  group('全部清掉', () {
    Future<void> clear(WidgetTester tester) async {
      await tester.tap(find.byTooltip('全部清掉'));
      await tester.pumpAndSettle();
    }

    final back = find.byKey(Keys.putBackCleared);

    testWidgets('復原 puts back all there was, the form put aside and the '
        'photo too', (tester) async {
      await openSheet(tester, ledger);
      await pressPad(tester, '4 2');
      await tester.tap(find.byKey(Keys.discard));
      await tester.pumpAndSettle();
      final aside = ledger.drafts.of('expense');
      await openSheet(tester, ledger);
      await note(tester, '等對方報價');
      form(tester).receipt = 'r1.etr';
      await pressPad(tester, '+ 8');
      await clear(tester);
      expect((form(tester).amount, form(tester).note), (0, ''));
      expect(state(tester).note.text, '');
      expect(form(tester).receipt, isNull);
      expect(ledger.drafts.of('expense'), isNull);
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect((form(tester).amount, form(tester).note), (50, '等對方報價'));
      expect(state(tester).note.text, '等對方報價');
      expect(form(tester).receipt, 'r1.etr');
      // The sum itself: 42+8, gone on with.
      await pressPad(tester, '0');
      expect(form(tester).amount, 122);
      expect(ledger.drafts.of('expense'), aside);
      expect(back, findsNothing);
      // Changed all the same, so leaving it asks.
      await cancel(tester, asked: true);
      expect(ledger.drafts.of('expense'), aside);
    });

    testWidgets('復原 goes once something else is typed, and with the sheet', (
      tester,
    ) async {
      await openSheet(tester, ledger);
      await pressPad(tester, '7 7');
      await clear(tester);
      expect(back, findsOneWidget);
      await pressPad(tester, '5');
      expect(back, findsNothing);
      await pressSave(tester);
      await openSheet(tester, ledger);
      expect(back, findsNothing);
    });

    testWidgets('with nothing to lose there is nothing to put back', (
      tester,
    ) async {
      await openSheet(tester, ledger);
      await clear(tester);
      expect(back, findsNothing);
    });

    testWidgets('what a tab was opened with is put back, and a form put aside '
        'that it did not start from was never cleared', (tester) async {
      await openSheet(tester, ledger);
      await pressPad(tester, '4 2');
      await tester.tap(find.byKey(Keys.discard));
      await tester.pumpAndSettle();
      final aside = ledger.drafts.of('expense');
      await openSheet(tester, ledger, draft: _coffee);
      await clear(tester);
      expect(form(tester).amount, 0);
      expect(ledger.drafts.of('expense'), aside);
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect((form(tester).amount, form(tester).account), (65, 'cash'));
      // As it opened: nothing to ask about.
      await cancel(tester, asked: false);
    });

    testWidgets('another tab offers nothing of it; back on the tab it does', (
      tester,
    ) async {
      await openSheet(tester, ledger);
      await pressPad(tester, '7 7');
      await clear(tester);
      await go(tester, ['^收入']);
      expect(back, findsNothing);
      await go(tester, ['^支出']);
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(form(tester).amount, 77);
    });
  });
}

/// A spending 記一筆 is opened with, as 再記一筆 does.
final _coffee = Entry(
  id: '',
  date: DateTime.utc(2026, 10, 4),
  type: EntryType.expense,
  amount: 65,
  account: 'cash',
  category: '飲食日常',
  note: '',
);
