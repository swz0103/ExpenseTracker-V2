import 'package:flutter/material.dart';

import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';

import '../../../core/ledger/ledger.dart';
import '../../../core/messages/account_messages.dart';
import '../../../core/widgets/shown_amounts.dart';
import 'account_card.dart';

/// [accounts] by kind, each kind where its first account stands and its
/// accounts in their order: 排序 moves the groups and the cards in them.
Map<AccountKind, List<Account>> accountGroups(List<Account> accounts) {
  final groups = <AccountKind, List<Account>>{};
  for (final a in accounts) {
    (groups[a.kind] ??= []).add(a);
  }
  return groups;
}

/// The accounts of one kind on 帳戶: the kind and how many, what they come
/// to on the right, and a card each, two to a row.
class AccountGroup extends StatelessWidget {
  const AccountGroup({
    super.key,
    required this.ledger,
    required this.kind,
    required this.accounts,
    required this.onOpen,
  });

  final Ledger ledger;
  final AccountKind kind;
  final List<Account> accounts;
  final ValueChanged<Account> onOpen;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _heading(),
      CardGrid(
        [
          for (final a in accounts)
            AccountCard(
              key: ValueKey(a.id),
              ledger: ledger,
              account: a,
              onTap: () => onOpen(a),
            ),
        ],
        gap: Space.s2,
        fit: AccountCard.fitOf(ledger, accounts),
      ),
    ],
  );

  /// 銀行 5 ……… 1,177,641; on the cards' group 應繳 7,680 in red while a
  /// statement asks for something, else 未出帳 3,149. The sum is in NT$, a foreign account at today's
  /// rate and one without a rate left out, as the net worth counts them.
  Widget _heading() {
    final cards = kind == AccountKind.card;
    int sumOf(int Function(Account) of) =>
        accounts.fold(0, (sum, a) => sum + of(a));
    int billed(int Function(Account) of) => sumOf(
      (a) =>
          ledger.marketData.valueAtHomeOn(of(a), a.currency, ledger.today) ?? 0,
    );
    final bills = ledger.statementService;
    final due = cards ? billed(bills.statementDue) : 0;
    final sum = !cards
        ? sumOf(ledger.balanceService.worthOf)
        : due > 0
        ? due
        : billed(bills.notBilled);
    final ofCards = due > 0 ? AccountWords.due : AccountWords.notBilled;
    final money = ledger.money(sum);
    final said = ledger.spoken(sum, sense: AmountSense.plain);
    return Padding(
      padding: const EdgeInsets.only(top: Space.s5, bottom: Space.s2),
      child: Semantics(
        header: true,
        label: AccountWords.group(
          kindName(kind),
          countOf(accounts.length, CountUnit.pieces),
          cards ? ofCards(said) : AccountWords.sum(said),
        ),
        excludeSemantics: true,
        child: Row(
          children: [
            Text(
              kindName(kind),
              style: const TextStyle(
                fontSize: TextSize.title,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(width: Space.s1),
            Text('${accounts.length}', style: mutedSmall),
            const SizedBox(width: Space.s2),
            Expanded(
              child: OneLine(
                cards ? ofCards(money) : money,
                alignment: AlignmentDirectional.centerEnd,
                style: TextStyle(
                  fontSize: TextSize.body,
                  fontWeight: FontWeight.w700,
                  color: due > 0 ? AppColors.negative : AppColors.muted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
