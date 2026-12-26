import 'package:flutter/material.dart';
import 'package:design/spacing.dart';

import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';
import 'package:design/display/amount.dart';

import '../../../core/widgets/shown_amounts.dart';
import '../model/compose_form.dart';
import 'compose_actions.dart';
import 'compose_chips.dart';
import 'owed_cards.dart';
import 'extras_fields.dart';

/// The 代墊 fields: whom the money is for or from, and the person's own
/// account that keeps what they owe, read and changed through
/// [ComposeActions].
final class LendFields {
  const LendFields(this._a);

  final ComposeActions _a;

  ComposeForm get _f => _a.form;

  /// 代墊 under 支出 (paid for someone) or 對方還錢 under 收入. Each
  /// person has an account of their own that keeps what they owe. Paid
  /// back, the sums they owe stand in place of the categories, to tick
  /// those being paid.
  List<Widget> build() {
    final person = _f.to.isEmpty ? null : _f.ledger.account(_f.to);
    final owed = _f.owedNow;
    // What they owe is in their own currency (review 42 #2).
    String theirs(int v) => _f.ledger.orDots(amountIn(v, _f.toCurrency));
    final name = person?.name ?? Words.addPerson;
    final String sub;
    if (person == null) {
      sub = '';
    } else if (_f.back) {
      final left = owed - _f.paidBack;
      sub = left <= 0 ? '· 還完不欠' : '· 還完欠 ${theirs(left)}';
    } else {
      sub = owed == 0 ? '· 目前沒有欠' : '· 目前欠 ${theirs(owed)}';
    }
    return [
      _a.hero(
        under: PersonPill(
          text: _f.back ? '$name 還錢' : '幫 $name 付',
          sub: sub,
          color: _a.color,
          onTap: _a.pickPerson,
          onClear: _a.viewing || _a.editing ? null : _a.unlend,
        ),
      ),
      if (_f.back) _owedCards() else _a.categories(expense: true),
      Padding(
        padding: const EdgeInsets.only(top: Space.s3),
        child: _a.accountPick(_f.back ? '收款帳戶' : '付款帳戶'),
      ),
      ExtrasFields(_a).build(expense: false),
    ];
  }

  /// Under the amount of a spending paid partly for others, in place of
  /// 常用: one's own share, then each person's, a tap to change it, ＋ for
  /// more people and a cross back to one's own spending.
  Widget row() {
    final shares = _f.lent ?? const <(String, int)>[];
    const mine = '自己';
    return UsualRow(
      lead: UsualChip(
        icon: Glyph.wallet,
        name: mine,
        amount: _f.ledger.orDots(amountIn(_f.own, _f.currency)),
        // One's own share, as a person's chip asks for theirs.
        onTap: () async {
          if (_a.viewing) return;
          final typed = await _a.ask(mine, _f.own, unit: _f.currency);
          if (typed != null) _a.update(() => _f.setOwn(typed));
        },
      ),
      [
        for (final (i, (person, value)) in shares.indexed)
          LentShareChip(
            name: _f.ledger.account(person).name,
            amount: _f.ledger.orDots(amountIn(value, _f.currency)),
            color: AppColors.receivable,
            onTap: _a.viewing
                ? null
                : () async {
                    final name = _f.ledger.account(person).name;
                    final typed = await _a.ask(
                      '幫$name付',
                      value,
                      unit: _f.currency,
                    );
                    if (typed != null) _a.update(() => _f.setLent(i, typed));
                  },
          ),
        if (!_a.viewing) ...[
          UsualChip(icon: Glyph.add, name: '代墊給…', onTap: _a.pickLent),
          IconButton(
            tooltip: '不代墊',
            onPressed: () => _a.update(_f.stopLending),
            icon: const GlyphIcon(
              Glyph.close,
              size: 16,
              color: AppColors.faint,
            ),
          ),
        ],
      ],
    );
  }

  /// What the person still owes, sum by sum, as cards to tick in a row;
  /// nothing while only looked at.
  Widget _owedCards() => _a.viewing
      ? const SizedBox.shrink()
      : OwedCardRow(
          sums: _f.owedSums,
          titleOf: _f.owedTitle,
          paying: _f.paying,
          color: _a.color,
          currency: _f.toCurrency,
          shown: _f.ledger.orDots,
          onToggle: (id) => _a.update(() => _f.togglePaying(id)),
        );
}
