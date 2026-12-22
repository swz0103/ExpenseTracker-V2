import 'package:design/display/amount.dart' show AmountSense;
import 'package:design/display/shown.dart';
import 'package:design/feedback.dart';
import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:ledger_entries/model.dart' show AccountKind;
import 'package:ledger_entries/model/goal.dart';
import 'package:shell/book.dart';

import '../model/goals_book.dart';

/// The goals module's pages.
abstract final class GoalsPages {
  /// 存錢目標.
  static const goals = PageKey('goals.goals');

  /// One goal, opened on its id.
  static const goal = PageKey('goals.goal');
}

/// What the app draws and asks for 存錢目標: an icon by its name, the
/// calculator an amount is typed on, an amount tapped to change it, and
/// a change the book may refuse.
final class GoalsLooks {
  const GoalsLooks({
    required this.glyphOf,
    required this.calculator,
    required this.amountTap,
    required this.refusalShown,
  });

  /// The glyph of an icon's name.
  final Glyph Function(String icon) glyphOf;

  /// The calculator: a title over it, starting from an amount, in a
  /// colour; null when closed without a figure.
  final Future<int?> Function(
    BuildContext context, {
    required String title,
    required int initial,
    required Color color,
  })
  calculator;

  /// An amount tapped to change it with the [calculator]: `minor` units
  /// of `currency`, fitted to its width, read out with its label.
  final Widget Function({
    required String label,
    required VoidCallback? onTap,
    required int minor,
    required String currency,
  })
  amountTap;

  /// Runs `command`; when the book refuses it, says why and returns
  /// false.
  final bool Function(BuildContext context, void Function() command)
  refusalShown;
}

/// One page of 存錢目標 as it is given: the book and frame ([page]), the
/// goals of that book ([book]) and what the app draws for it ([looks]).
final class GoalsScope {
  const GoalsScope(this.page, this.book, this.looks);

  final PageContext page;
  final GoalsBook book;
  final GoalsLooks looks;

  ShellNav get nav => page.nav;

  Shown get _shown => Shown(page.book.amountsHidden);

  /// [value] as an amount is written, dots while amounts are hidden.
  String money(int value) => _shown.money(value);

  /// [value] with its sign, dots while amounts are hidden.
  String signedMoney(int value) => _shown.moneySigned(value);

  /// [value] as a screen reader says it.
  String spoken(int value) => _shown.spoken(value, sense: AmountSense.plain);

  /// [value] put in or taken out as a screen reader says it, its
  /// direction in words.
  String spokenChange(int value) => _shown.spoken(value);

  /// The colour [goal] is shown in, light and dark.
  static Color colorOf(Goal goal) => shownColor(Color(goal.color));

  /// What the accounts money is kept in hold in all, in the home
  /// currency: what the goals are a share of.
  int get held {
    var sum = 0;
    for (final kind in const [
      AccountKind.cash,
      AccountKind.bank,
      AccountKind.wallet,
    ]) {
      for (final account in page.book.openAccounts(kind)) {
        sum += page.book.worthOf(account.id);
      }
    }
    return sum;
  }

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
