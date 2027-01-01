import 'package:flutter/material.dart';

import 'package:design/design_system.dart';
import 'package:design/display/amount.dart' show AmountSense;
import 'package:design/display/date.dart';
import 'package:design/glyphs.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';
import 'package:domain/credit_cards.dart';

import '../../../../design_system/display/status.dart';
import '../../../core/ledger/ledger.dart';
import '../../../core/messages/account_messages.dart';
import '../../../core/widgets/icons.dart';
import '../../../core/widgets/shown_amounts.dart';

/// A kind of account as 帳戶 heads its group and an account's card in the
/// form writes it.
String kindName(AccountKind kind) => switch (kind) {
  AccountKind.bank => Words.bankKind,
  AccountKind.wallet => '電子支付',
  AccountKind.cash => '現金',
  AccountKind.card => '信用卡',
  AccountKind.loan => '貸款',
  AccountKind.receivable => Words.lend,
};

/// The kind of an account as its card writes it, a foreign one with its
/// currency.
String cardKindLabel(Account account) => account.foreign && !account.kind.isDebt
    ? '${kindName(account.kind)} · ${account.currency}'
    : kindName(account.kind);

/// An account on 帳戶, two to a row: its name and icon, one large figure
/// (the balance; on a credit card what the last statement still asks) and
/// a line at the foot when there is something to say: when the bill is
/// due, or what a foreign balance is worth.
class AccountCard extends StatelessWidget {
  const AccountCard({
    super.key,
    required this.ledger,
    required this.account,
    this.onTap,
  });

  final Ledger ledger;
  final Account account;
  final VoidCallback? onTap;

  static const figureStyle = TextStyle(
    fontSize: TextSize.large,
    fontWeight: FontWeight.w800,
    height: 1.15,
  );

  static const _padding = Space.s3;

  /// Whether [accounts]' figures fit two cards to a row.
  static FigureFit fitOf(Ledger ledger, List<Account> accounts) => FigureFit(
    [for (final a in accounts) figureOf(ledger, a)],
    figureStyle,
    across: _padding * 2,
  );

  /// The amount [account]'s card shows, before it is written.
  static int _amount(Ledger ledger, Account account) => switch (account.kind) {
    AccountKind.card when _settled(ledger, account) =>
      ledger.statementService.notBilled(account),
    AccountKind.card => ledger.statementService.statementDue(account),
    _ => ledger.balanceService.balance(account.id),
  };

  /// Whether the last statement of the card [account] is paid: its card
  /// then shows what the next one comes to, as its page does.
  static bool _settled(Ledger ledger, Account account) =>
      ledger.statementService.statementDue(account) == 0;

  static String figureOf(Ledger ledger, Account account) =>
      ledger.moneyIn(_amount(ledger, account), account.currency);

  @override
  Widget build(BuildContext context) {
    final color = accountColor(account);
    final amount = _amount(ledger, account);
    final note = _note();
    return ColorCard(
      color: color,
      radius: Radii.largeIncreased,
      padding: const EdgeInsets.all(_padding),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        // Taller beside a taller card: the figure keeps to the foot.
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _name()),
              const SizedBox(width: Space.s1),
              GlyphIcon(accountIcon(account), size: 22, color: deepOf(color)),
            ],
          ),
          _foot(amount, note, color),
        ],
      ),
    );
  }

  /// The name on one line, a little smaller where it just does not fit; a
  /// long one on two rather than cut.
  Widget _name() {
    const style = TextStyle(
      fontSize: TextSize.body,
      fontWeight: FontWeight.w700,
    );
    return account.name.characters.length <= 8
        ? OneLine(account.name, style: style)
        : WholeText(account.name, lines: 2, style: style);
  }

  /// The figure, and [note] at the right of it on the same line
  /// (2026-12-25); under it where the two do not fit, as with large text
  /// or a long one, such as 順延至 10/12.
  Widget _foot(int amount, String note, Color color) => Padding(
    padding: const EdgeInsets.only(top: Space.s1),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.end,
      spacing: Space.s1,
      children: [
        OneLine(
          figureOf(ledger, account),
          semanticsLabel:
              '${_figureName()} '
              '${ledger.spoken(amount, currency: account.currency, sense: AmountSense.plain)}',
          style: figureStyle.copyWith(
            color: !account.kind.isDebt && amount < 0
                ? AppColors.negative
                : AppColors.ink,
          ),
        ),
        if (note.isNotEmpty)
          Padding(
            // Up to the figure's own line: its larger digits stand higher
            // over the foot of their box.
            padding: const EdgeInsets.only(bottom: 1),
            child: OneLine(
              note,
              style: TextStyle(fontSize: TextSize.small, color: deepOf(color)),
            ),
          ),
      ],
    ),
  );

  String _figureName() => switch (account.kind) {
    AccountKind.card when _settled(ledger, account) => AccountWords.unbilled,
    AccountKind.card => AccountWords.dueNow,
    _ => AccountWords.balance,
  };

  /// The line at the foot: a card's bill (10/15 繳, or 順延至 10/12 when
  /// the due day is a day off; 今天繳款 and 已逾期 2 天 as the card's page
  /// says them; once it is paid 10/25 結帳, of the next), a foreign balance's worth today as the net
  /// worth counts it.
  String _note() {
    if (account.kind == AccountKind.card) {
      if (_settled(ledger, account)) {
        return AccountWords.closesOn(
          formatMd(ledger.statementService.nextClose(account)),
        );
      }
      final status = ledger.statementService.billStatus(account);
      if (status is! BillDue) return cardBillWords(status);
      final (_, _, due) = ledger.statementService.statement(account);
      return postponedTo(due, payByOf(due)) ??
          AccountWords.dueOn(formatMd(due));
    }
    if (!account.foreign) return '';
    final home = ledger.balanceService.ratedWorthOf(account);
    return home == null ? '' : AccountWords.about(ledger.money(home));
  }
}
