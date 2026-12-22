import 'package:design/words/words.dart';

import 'package:design/sizes.dart';
import 'package:flutter/material.dart';

import 'package:design/glyphs.dart';

import 'icons.dart';

import 'package:design/theme.dart';
import 'package:design/design_system.dart';

import '../ledger/ledger.dart';
import 'shown_amounts.dart';

import 'package:design/shape.dart';
import 'package:design/spacing.dart';

import 'pickers_days.dart';

/// A bottom sheet with a title over [builder]'s content. The sheet's own
/// drag handle closes it (down to the page below, when opened from one);
/// a picker that only chooses something needs no back arrow of its own.
///
/// [height] gives the sheet a fixed share of the screen, as [sheetHeight]
/// for the pickers 記一筆 opens.
Future<T?> showChildPage<T>(
  BuildContext context, {
  required String title,
  required Widget Function(BuildContext) builder,
  double? height,
}) {
  return showSheet<T>(
    context,
    (context) => Padding(
      padding: const EdgeInsets.fromLTRB(Space.s4, 0, Space.s4, Space.s4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: TextSize.title,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: Space.s2),
          Flexible(child: builder(context)),
        ],
      ),
    ),
    capHeight: true,
    height: height,
  );
}

/// One choice in [pickOption].
final class Option<T> {
  const Option(this.value, this.label, this.icon, this.color);

  final T value;
  final String label;
  final Glyph icon;
  final Color color;
}

/// The open accounts as choices, each with its mark: of [among] when
/// given; only those kept in [currency] when it is given; and only those
/// [where] lets through.
List<Option<String>> accountOptions(
  Ledger ledger, {
  String? currency,
  bool Function(Account account)? where,
  List<Account>? among,
}) => [
  for (final a in among ?? ledger.accounts.open)
    if ((currency == null || a.currency == currency) &&
        (where == null || where(a)))
      Option(a.id, a.name, accountIcon(a), accountColor(a)),
];

/// The open categories of income, or of spending, as choices; only those
/// [where] lets through when it is given.
List<Option<String>> categoryOptions(
  Ledger ledger, {
  required bool income,
  bool Function(Category category)? where,
}) => [
  for (final c in ledger.categories.forEntries(income: income))
    if (where == null || where(c))
      Option(c.name, c.name, iconFor(c.icon), shownColor(Color(c.color))),
];

/// A grid of choices, [columns] to a row; the chosen one has a coloured
/// background only.
Future<T?> pickOption<T>(
  BuildContext context, {
  required String title,
  required List<Option<T>> options,
  required T? selected,
  int columns = 4,
  double? height,
}) {
  return showChildPage<T>(
    context,
    title: title,
    height: height,
    builder: (context) => SingleChildScrollView(
      child: OptionGrid<T>(
        options: options,
        selected: selected,
        columns: columns,
        onPick: (value) => Navigator.of(context).pop(value),
      ),
    ),
  );
}

/// The choices of [pickOption] as a grid, for a page of its own or one
/// opened inside another sheet. The chosen one is tinted and ringed in
/// [ring] when given, or has a soft background.
class OptionGrid<T> extends StatelessWidget {
  const OptionGrid({
    super.key,
    required this.options,
    required this.selected,
    required this.onPick,
    this.columns = 4,
    this.ring,
    this.chosen,
  });

  final List<Option<T>> options;
  final T? selected;

  /// Every one chosen when any number can be, in place of [selected].
  final Set<T>? chosen;
  final ValueChanged<T> onPick;
  final int columns;
  final Color? ring;

  @override
  Widget build(BuildContext context) {
    final rows = [
      for (var i = 0; i < options.length; i += columns)
        options.sublist(
          i,
          i + columns < options.length ? i + columns : options.length,
        ),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final row in rows)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.s2),
            child: Row(
              children: [
                for (var i = 0; i < columns; i++) ...[
                  if (i > 0) const SizedBox(width: Space.s2),
                  Expanded(
                    child: i < row.length
                        ? _OptionCell(
                            option: row[i],
                            picked:
                                chosen?.contains(row[i].value) ??
                                row[i].value == selected,
                            ring: ring,
                            onTap: () => onPick(row[i].value),
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _OptionCell<T> extends StatelessWidget {
  const _OptionCell({
    required this.option,
    required this.picked,
    required this.onTap,
    this.ring,
  });

  final Option<T> option;
  final bool picked;
  final VoidCallback onTap;
  final Color? ring;

  @override
  Widget build(BuildContext context) {
    final edge = ring;
    final radius = BorderRadius.circular(Radii.large);
    // The tint and ring mark the pick to the eye; a screen reader is told
    // it as selected.
    return Semantics(
      button: true,
      selected: picked,
      inMutuallyExclusiveGroup: true,
      child: _cell(edge, radius),
    );
  }

  Widget _cell(Color? edge, BorderRadius radius) {
    return Material(
      color: pickedFill(
        edge ?? AppColors.accent,
        picked: picked,
        rest: !picked
            ? Colors.transparent
            : edge?.withValues(alpha: 0.12) ?? AppColors.selected,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: picked && edge != null && !Shade.dark
            ? BorderSide(color: edge, width: 1.5)
            : BorderSide.none,
      ),
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            vertical: Space.s2,
            horizontal: Space.half,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              RoundIcon(option.icon, option.color, size: IconTile.row),
              const SizedBox(height: Space.s2),
              WholeText(
                option.label,
                style: TextStyle(
                  fontSize: TextSize.small,
                  fontWeight: picked ? FontWeight.w700 : FontWeight.w500,
                  // The ring and its tint mark the pick; the words stay
                  // in ink, which reads on the tint (review 76, 8: a
                  // category's own colour on its 12% tint fell to 4.1:1).
                  color: pickedInk(edge ?? AppColors.accent, picked: picked),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The open accounts to choose from, two to a row in groups by kind:
/// banks, cash, then cards and e-wallets, then the rest; each with its
/// balance. Of [among] when given, and only those kept in [currency]
/// when it is given.
Future<String?> pickAccount(
  BuildContext context,
  Ledger ledger, {
  required String title,
  required String? selected,
  String? currency,
  List<Account>? among,
  double? height = sheetHeight,
}) {
  return showChildPage<String>(
    context,
    title: title,
    height: height,
    builder: (context) => SingleChildScrollView(
      child: AccountChoices(
        ledger: ledger,
        selected: selected,
        currency: currency,
        among: among,
        onPick: (id) => Navigator.of(context).pop(id),
      ),
    ),
  );
}

/// The accounts of [pickAccount], for a page of its own or one opened
/// inside another sheet; the chosen one ringed in [ring].
class AccountChoices extends StatelessWidget {
  const AccountChoices({
    super.key,
    required this.ledger,
    required this.selected,
    required this.onPick,
    this.currency,
    this.among,
    this.ring = AppColors.accent,
    this.off,
  });

  final Ledger ledger;
  final String? selected;
  final ValueChanged<String> onPick;
  final String? currency;
  final List<Account>? among;
  final Color ring;

  /// Shown faded and not to be picked, such as a transfer's other end.
  final String? off;

  @override
  Widget build(BuildContext context) {
    final open = [
      for (final a in among ?? ledger.accounts.open)
        if (currency == null || a.currency == currency) a,
    ];
    final groups = [
      (Words.bankKind, {AccountKind.bank}),
      ('現金', {AccountKind.cash}),
      ('卡片與電子支付', {AccountKind.card, AccountKind.wallet}),
      ('其他', {AccountKind.loan, AccountKind.receivable}),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (name, kinds) in groups)
          if (open.any((a) => kinds.contains(a.kind))) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Space.half,
                Space.s2,
                Space.half,
                Space.s2,
              ),
              child: Text(
                name,
                style: const TextStyle(
                  fontSize: TextSize.caption,
                  fontWeight: FontWeight.w700,
                  color: AppColors.muted,
                ),
              ),
            ),
            _Pairs([
              for (final a in open)
                if (kinds.contains(a.kind))
                  _AccountChoice(
                    account: a,
                    balance: ledger.moneyIn(
                      ledger.balanceService.balance(a.id),
                      a.currency,
                    ),
                    picked: a.id == selected,
                    ring: ring,
                    onTap: a.id == off ? null : () => onPick(a.id),
                  ),
            ]),
          ],
      ],
    );
  }
}

/// Widgets two to a row, the last alone on the left when odd.
class _Pairs extends StatelessWidget {
  const _Pairs(this.children);

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    // One to a row with large text, so a name and its balance are whole.
    if (largeText(context)) {
      return Column(
        children: [
          for (final child in children)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.s2),
              child: child,
            ),
        ],
      );
    }
    return Column(
      children: [
        for (var i = 0; i < children.length; i += 2)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.s2),
            child: Row(
              children: [
                Expanded(child: children[i]),
                const SizedBox(width: Space.s2),
                Expanded(
                  child: i + 1 < children.length
                      ? children[i + 1]
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// One account in [AccountChoices]: its mark, name and balance; the mark
/// grey until chosen.
class _AccountChoice extends StatelessWidget {
  const _AccountChoice({
    required this.account,
    required this.balance,
    required this.picked,
    required this.ring,
    required this.onTap,
  });

  final Account account;
  final String balance;
  final bool picked;
  final Color ring;

  /// Null for one that cannot be picked, shown faded.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(Radii.large);
    return Semantics(
      button: true,
      enabled: onTap != null,
      selected: picked,
      inMutuallyExclusiveGroup: true,
      child: Opacity(opacity: onTap == null ? 0.4 : 1, child: _cell(radius)),
    );
  }

  Widget _cell(BorderRadius radius) {
    return Material(
      color: pickedFill(
        ring,
        picked: picked,
        rest: picked ? ring.withValues(alpha: 0.12) : PressColors.choice,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: picked && !Shade.dark
            ? BorderSide(color: ring, width: 1.5)
            : BorderSide.none,
      ),
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Controls.tall),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Space.s2,
              vertical: Space.s2,
            ),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.white,
                    borderRadius: BorderRadius.circular(Radii.small),
                  ),
                  child: GlyphIcon(
                    accountIcon(account),
                    size: 17,
                    color: picked && !Shade.dark ? ring : AppColors.muted,
                  ),
                ),
                const SizedBox(width: Space.s2),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      WholeText(
                        account.name,
                        style: TextStyle(
                          fontSize: TextSize.body,
                          fontWeight: FontWeight.w700,
                          color: pickedInk(ring, picked: picked),
                        ),
                      ),
                      OneLine(
                        balance,
                        style: TextStyle(
                          fontSize: TextSize.caption,
                          color: pickedInk(
                            ring,
                            picked: picked,
                            rest: PressColors.quiet,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A month calendar, six rows from Sunday; days before [earliest] and
/// after [latest] cannot be chosen and days in [marked] have a dot.
Future<DateTime?> pickDate(
  BuildContext context, {
  required String title,
  required DateTime selected,
  DateTime? earliest,
  required DateTime latest,
  Set<DateTime> marked = const {},
  DateTime? today,
  double? height,
}) {
  return showChildPage<DateTime>(
    context,
    title: title,
    height: height,
    builder: (context) => SingleChildScrollView(
      child: DayChoices(
        selected: selected,
        earliest: earliest,
        latest: latest,
        marked: marked,
        today: today,
        onPick: (day) => Navigator.of(context).pop(day),
      ),
    ),
  );
}
