import '../../../core/messages/trade_messages.dart';

import 'package:flutter/material.dart';

import '../../../core/ledger/ledger.dart';

import 'package:design/glyphs.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';
import 'package:design/display/date.dart';
import 'package:design/display/amount.dart';

import '../../../core/widgets/calculator.dart';
import '../../../core/widgets/shown_amounts.dart';
import '../model/compose_form.dart';
import 'compose_actions.dart';
import 'compose_chips.dart';
import 'compose_widgets.dart';
import 'fields_fold.dart';
import 'note_field.dart';
import 'pad_typing.dart';
import 'holding_cards.dart';
import 'trade_cards.dart';

import 'package:design/words/words.dart';

/// What each [ShareChange] is called, in its order: 沒有, 配股, 分割, 減資.
const _shareChangeNames = ['沒有', '配股', '分割', '減資'];

/// The investment fields: a buy or sale from shares and price with the
/// broker's fee and tax, or a dividend with its premium and any change in
/// the shares held. They read and change the form through [ComposeActions].
final class InvestmentFields {
  const InvestmentFields(this._a);

  final ComposeActions _a;

  ComposeForm get _f => _a.form;

  /// The fields, in the order a trade is written down.
  List<Widget> build(BuildContext context) {
    final sell = _f.trade == EntryType.sell;
    const trades = [EntryType.buy, EntryType.sell, EntryType.dividend];
    // In the order a trade is written down: buy, sell or dividend; what it
    // comes to, large, where the other tabs have their amount; what, how
    // many at what price; when and from where; then the rest folded away.
    return [
      Padding(
        padding: const EdgeInsets.only(top: Space.s1),
        child: Segments(
          labels: const ['買進', '賣出', Words.dividend],
          selected: trades.indexOf(_f.trade),
          selectedColor: _a.color,
          onChanged: (i) => _a.changeTrade(trades[i]),
        ),
      ),
      if (_f.trading)
        AmountHero(
          label: sell ? '實收' : '應付',
          unit: sell ? '實收' : '應付',
          value: groupDigits(_f.settlement),
          color: _a.color,
          onTap: null,
        )
      else
        _a.hero(unit: Words.dividend),
      _codes(),
      if (_f.trading)
        _a.pair(
          TradeFigureCard(
            icon: Glyph.briefcase,
            label: '股數',
            value: groupDigits(_f.shares),
            current: _boxed(PadField.shares, _f.shares == 0),
            // What there is to sell.
            under: switch (_f.heldShares) {
              final held? when sell => TradeWords.held(_f.ledger.shares(held)),
              _ => null,
            },
            onTap: () => _figure(PadField.shares, () async {
              final value = await _a.ask('股數', _f.shares, unit: '股');
              if (value != null) _a.update(() => _f.setShares(value));
            }),
          ),
          TradeFigureCard(
            icon: Glyph.coins,
            label: '成交價',
            value: plainPrice(_f.price),
            current: _boxed(PadField.price, _f.shares > 0 && _f.price == 0),
            under: switch (_f.closeNear) {
              final close? => TradeWords.close(stockPrice(close)),
              null => null,
            },
            warned: _f.priceFarFromClose,
            onTap: () => _figure(PadField.price, () async {
              final value = await showPriceCalculator(
                context,
                title: '成交價',
                initial: _f.price,
                color: _a.color,
              );
              if (value != null) _a.update(() => _f.setPrice(value));
            }),
          ),
        ),
      _a.pair(
        _a.accountPick(_f.trade == EntryType.buy ? '扣款帳戶' : '入帳帳戶'),
        _a.datePick(),
      ),
      if (_f.trading) _tradeFold() else _dividendFold(context),
    ];
  }

  /// A trade's sums, what a sale made and the note, folded away: closed,
  /// its pill says the fee and tax.
  Widget _tradeFold() {
    final (fee, tax) = _f.charges;
    final suggested = _f.suggested;
    final sell = _f.trade == EntryType.sell;
    final settles = _f.settlement;
    final open = _f.more || _a.viewing;
    // What the shares cost shows only with the fold open: closed, it is
    // not worked out.
    final cost = open ? _f.saleCost : null;
    final settled = _f.settles;
    final ledger = _f.ledger;
    return FieldsFold(
      viewing: _a.viewing,
      onToggle: () => _a.update(() => _f.more = !_f.more),
      closed: [
        '手續費 ${groupDigits(fee)}',
        if (sell) '證交稅 ${groupDigits(tax)}',
        if (_a.note.text.trim().isNotEmpty) _a.note.text.trim(),
      ].join(' · '),
      brief: Words.fee,
      open: open,
      body: [
        // What it settles at, as a sum: the trade, then the fee and tax
        // taken off a sale or added to a buy; the charges can be changed.
        SettlementRow(
          sell: sell,
          amount: _f.amount,
          fee: fee,
          suggestedFee: suggested.$1,
          tax: tax,
          suggestedTax: suggested.$2,
          onAmount: _a.viewing ? null : _a.calculate,
          onFee: _a.viewing
              ? null
              : () => _change(Words.fee, fee, (v) => _f.tradeFee = v),
          onTax: _a.viewing
              ? null
              : () => _change('證交稅', tax, (v) => _f.tradeTax = v),
        ),
        if (!_a.viewing && _f.dayTradeOffered)
          _twoWays(
            TradeWords.soldAs,
            TradeWords.soldAsChoices,
            second: _f.dayTrade,
            onChanged: (second) => _f.dayTrade = second,
          ),
        if (sell && !_a.viewing)
          _twoWays(
            TradeWords.costBy,
            TradeWords.costByChoices,
            second: _f.average,
            onChanged: (second) => _f.average = second,
          ),
        if (_f.amount > 0)
          Padding(
            padding: const EdgeInsets.only(top: Space.s2),
            child: TradeOutcomeCard(
              title: cost == null ? '交割' : '已實現損益',
              sub: cost == null
                  ? settlesOn(settled)
                  : '成本 ${ledger.money(cost)} · 交割 ${settlesOn(settled)}',
              // What the shares cost is the book's, not what is being
              // typed: hidden with the rest, which way it went too.
              value: cost == null ? null : ledger.moneySigned(settles - cost),
              spokenValue: cost == null
                  ? null
                  : ledger.spoken(settles - cost, sense: AmountSense.gain),
              color: cost == null
                  ? AppColors.positive
                  : ledger.amounts.hidden
                  ? AppColors.ink
                  : AppColors.ofMarket(settles - cost),
            ),
          ),
        NoteField(controller: _a.note, viewing: _a.viewing, lines: 2),
      ],
    );
  }

  /// A choice of two about a sale, [label] before them: whether it is the
  /// [second], and what choosing does.
  Widget _twoWays(
    String label,
    List<String> ways, {
    required bool second,
    required void Function(bool second) onChanged,
  }) => Padding(
    padding: const EdgeInsets.only(top: Space.s2),
    child: Row(
      children: [
        Padding(
          padding: const EdgeInsets.only(left: Space.s1, right: Space.s2),
          child: Text(
            label,
            style: const TextStyle(
              fontSize: TextSize.caption,
              fontWeight: FontWeight.w700,
              color: AppColors.muted,
            ),
          ),
        ),
        Expanded(
          child: Segments(
            labels: ways,
            selected: second ? 1 : 0,
            selectedColor: _a.color,
            onChanged: (i) => _a.update(() => onChanged(i == 1)),
          ),
        ),
      ],
    ),
  );

  /// A dividend's change in shares, its premium and the note, folded
  /// away.
  Widget _dividendFold(BuildContext context) {
    final change = _f.shareChangeKind;
    // A split brings no cash for the premium to be taken from.
    final premium =
        !_f.reducing && (change != ShareChange.split || _f.withheld > 0);
    final filled = [
      if (_f.shareChange)
        '${_shareChangeNames[change.index]} ${groupDigits(_f.shares)} 股',
      if (_f.withheld > 0) '二代健保 ${groupDigits(_f.withheld)}',
      if (_a.note.text.trim().isNotEmpty) _a.note.text.trim(),
    ];
    return FieldsFold(
      viewing: _a.viewing,
      onToggle: () => _a.update(() => _f.more = !_f.more),
      closed: filled.isEmpty ? '配股、二代健保、備註' : filled.join(' · '),
      open: _f.more || _a.viewing,
      body: [
        if (!_a.viewing || _f.shareChange) ...[
          const GroupLabel('股數有變動'),
          Segments(
            labels: _shareChangeNames,
            selected: change.index,
            selectedColor: _a.color,
            onChanged: (i) =>
                _a.update(() => _f.setShareChange(ShareChange.values[i])),
          ),
        ],
        _changeBoxes(context, change, premium: premium),
        if (!_a.viewing && (_f.shareChange ? _f.heldShares != null : premium))
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.s1, Space.s2, Space.s1, 0),
            child: Text(
              _f.shareChange
                  ? TradeWords.countedOn(_f.ledger.shares(_f.heldShares ?? 0))
                  : _f.premiumKnown
                  ? TradeWords.premiumWorkedOut
                  : TradeWords.premiumOnNotice,
              style: mutedSmall,
            ),
          ),
        NoteField(controller: _a.note, viewing: _a.viewing, lines: 2),
      ],
    );
  }

  /// The shares a [change] adds or takes away, what they are worked out
  /// from, and the [premium], side by side.
  Widget _changeBoxes(
    BuildContext context,
    ShareChange change, {
    required bool premium,
  }) => Padding(
    padding: const EdgeInsets.only(top: Space.s2),
    child: Row(
      children: [
        if (_f.shareChange) ...[
          Expanded(
            child: SettlementBox(
              '${_shareChangeNames[change.index]}'
                  '${change == ShareChange.capitalReduction ? '減少' : '增加'}',
              '${groupDigits(_f.shares)} 股',
              _a.viewing
                  ? null
                  : () async {
                      final value = await _a.ask(
                        _f.reduce ? '減少股數' : '增加股數',
                        _f.shares,
                        unit: '股',
                      );
                      if (value != null) {
                        _a.update(() => _f.shares = value);
                      }
                    },
            ),
          ),
          const SizedBox(width: Space.s2),
          if (_f.heldShares != null && !_a.viewing) ...[
            Expanded(child: _rateBox(context, change)),
            if (premium) const SizedBox(width: Space.s2),
          ],
        ],
        if (premium)
          Expanded(
            child: SettlementBox(
              '二代健保',
              groupDigits(_f.withheld),
              _a.viewing
                  ? null
                  : () async {
                      final value = await _a.ask('二代健保補充保費', _f.withheld);
                      if (value != null) {
                        _a.update(() => _f.premium = value);
                      }
                    },
            ),
          ),
      ],
    ),
  );

  /// What the company says of [change], such as 1 股變幾股: typed, the
  /// shares are worked out from it ([TradeFields.sharesFromRate]).
  Widget _rateBox(BuildContext context, ShareChange change) {
    final label = switch (change) {
      ShareChange.split => TradeWords.splitRate,
      ShareChange.capitalReduction => TradeWords.reductionRate,
      _ => TradeWords.stockRate,
    };
    return SettlementBox(label, TradeWords.workOut, () async {
      final rate = await showPriceCalculator(
        context,
        title: label,
        initial: 0,
        color: _a.color,
      );
      if (rate != null && rate > 0) {
        _a.update(() => _f.shares = _f.sharesFromRate(rate));
      }
    });
  }

  /// Whether [field]'s card is boxed: the one the keypad types into, or
  /// without the keypad the one to fill next, as [next] says.
  bool _boxed(PadField field, bool next) =>
      _a.padShown ? _a.typing.tradeField == field : next;

  /// A figure's card tapped: with the keypad, the keys move to it; tapped
  /// again, or without the keypad, [ask] opens the calculator for it.
  Future<void> _figure(PadField field, Future<void> Function() ask) async {
    if (_a.padShown && _a.typing.tradeField != field) {
      _a.update(() => _a.typing.tradeField = field);
      return;
    }
    await ask();
  }

  /// The holdings as one row of pills, and the square that opens them all.
  Widget _codes() => HoldingCodeRow(
    holdings: _f.ledger.holdings.all,
    picked: _f.holding,
    onPick: (code) => _a.update(() => _f.holding = code),
    onAll: _a.pickHolding,
  );

  /// Asks for a charge of the trade, [label] now [value], and keeps
  /// what is typed.
  Future<void> _change(
    String label,
    int value,
    void Function(int value) keep,
  ) async {
    final typed = await _a.ask(label, value);
    if (typed != null) _a.update(() => keep(typed));
  }
}
