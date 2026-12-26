import 'package:design/display/amount.dart';
import 'package:design/theme.dart';
import 'package:design/words/status_words.dart';
import 'package:design/words/words.dart';
import 'package:domain/data_exchange.dart' show shopName;
import 'package:flutter/material.dart';

import '../ledger/ledger.dart';
import 'icons.dart' show entryColor;

// What a row says of an entry, on the screen and to a screen reader: its
// name, the line under it, its amount and the amount's colour. The row
// itself is in entry_tile.dart.

/// 「2330 台積電」, or only the code while the name is not known (the
/// name then falls back to the code).
String holdingLabel(Holding h) =>
    h.name == h.code || h.name.isEmpty ? h.code : '${h.code} ${h.name}';

/// The colour of [e]'s amount: refunds in a quiet colour, as they give
/// spending back rather than bring income, and so is what only puts a
/// balance or a number of shares right.
Color entryTone(Entry e) => e.isRefund || e.isReconciliation || _onlyShares(e)
    ? AppColors.muted
    : entryColor(e.type);

/// Whether [e] changes only how many shares are held, as a split does: no
/// money came with it, so a row says the shares and not 0 元 (A56, F62).
bool _onlyShares(Entry e) =>
    e.type == EntryType.dividend && e.shares != 0 && e.settlement == 0;

/// What [_onlyShares] is called: 分割, 配股 or 減資.
String _shareWord(Entry e) => e.isReduction
    ? '減資'
    : e.split
    ? '分割'
    : '配股';

/// [item]'s amount in its account's currency, as the screens write it.
String recurringAmount(Ledger ledger, Recurring item) =>
    amountIn(item.amount, ledger.account(item.account).currency);

/// How [e]'s amount reads: spending (−) for spending and buys, nothing
/// for a transfer, a refund (+, read 退款) for spending given back,
/// income (+) for the rest.
AmountSense entrySense(Entry e) => switch (e.type) {
  EntryType.expense || EntryType.buy => AmountSense.spending,
  EntryType.transfer => AmountSense.plain,
  _ when e.isRefund => AmountSense.refund,
  _ => AmountSense.income,
};

/// What a trade or dividend is called when read out: 買進, 賣出, 股息 or
/// 減資. They move money without being the month's spending or income,
/// so they are not read as 支出 or 收入. Null for any other entry.
String? tradeWord(Entry e) => switch (e.type) {
  EntryType.buy => '買進',
  EntryType.sell => '賣出',
  EntryType.dividend when e.isReduction => '減資',
  EntryType.dividend => Words.dividend,
  _ => null,
};

/// What a screen reader says for [entryAmount]: 支出 200 元, 收入 52,000
/// 元, 退款 300 元, and for a trade what reached or left its account,
/// 買進 105,089 元; 正 121 元 for a reconciliation, 分割 3,000 股 for what
/// changes only the shares; 金額已隱藏 while [hidden]. With [gross], a
/// trade reads its traded value instead, for a screen that shows that.
String entrySpoken(
  Entry e, {
  String currency = homeCode,
  bool hidden = false,
  bool gross = false,
}) {
  if (e.isReconciliation) {
    // Neither spending nor income (D154): how the balance moved.
    return spokenAmount(
      e.type == EntryType.expense ? -e.amount : e.amount,
      currency: currency,
      sense: AmountSense.signed,
      hidden: hidden,
    );
  }
  if (_onlyShares(e)) {
    return hidden
        ? '${_shareWord(e)} $hiddenSpoken'
        : '${_shareWord(e)} ${countOf(e.shares.abs(), CountUnit.shares)}';
  }
  final word = tradeWord(e);
  if (word == null) {
    return spokenAmount(
      e.amount,
      currency: currency,
      sense: entrySense(e),
      hidden: hidden,
    );
  }
  final size = spokenAmount(
    gross ? e.amount : e.settlement.abs(),
    currency: currency,
    hidden: hidden,
  );
  return '$word $size';
}

/// `−200`, `+52,000`, or a plain amount for transfers, in the [currency]
/// of the entry's account. A trade or dividend shows what reached or left
/// the account (`Entry.settlement`), fee, tax and premium counted; one
/// that brought no money, only shares, says those: `+3,000 股`.
String entryAmount(Entry e, {String currency = homeCode}) {
  if (_onlyShares(e)) {
    final shares = countOf(e.shares.abs(), CountUnit.shares);
    return e.shares < 0 ? '−$shares' : '+$shares';
  }
  final amount = amountIn(
    e.isInvestment ? e.settlement.abs() : e.amount,
    currency,
  );
  return switch (e.type) {
    EntryType.expense || EntryType.buy => '−$amount',
    EntryType.transfer => amount,
    _ => '+$amount',
  };
}

/// What a row calls [e]: what the person wrote of it, else the shop, else
/// its category. An e-invoice goes by its shop, as its note is what was
/// bought and a number (2026-12-25).
String entryName(Entry e) {
  final shop = _shopOf(e);
  final written = e.note.isNotEmpty && e.mark != EntryMark.invoice;
  return shop.isEmpty || written ? e.title : shop;
}

/// The shop of [e] as a row says it: one written before the names of
/// companies were made short is shown short too, and kept as written.
String _shopOf(Entry e) => shopName(e.merchant);

/// What a row says under [e]'s name ([entryName]): 「星巴克 · 隨身現金」,
/// its merchant and account, its category in place of a merchant that is
/// the name itself, or the two accounts of a transfer. Under a name the
/// person wrote, the category is told by the icon and the colour beside it
/// (2026-12-23), so in words only to a screen reader ([entryDetailSpoken]).
/// On the page of the account [on], that one is not named again on every
/// row; empty when nothing is left.
String entryDetail(Ledger ledger, Entry e, {String? on}) {
  final detail = _detailOf(ledger, e, on: on);
  // A 預定 entry says so first: it counts nowhere until its day (D25).
  if (!isPlanned(e, ledger.today)) return detail;
  return [StatusWords.planned, if (detail.isNotEmpty) detail].join(' · ');
}

/// [entryDetail] as a screen reader says it: with the category, and a
/// refund without its ↩ and with its original after a comma, 退款，原：
/// 午餐.
String entryDetailSpoken(Ledger ledger, Entry e, {String? on}) {
  final detail = _detailOf(ledger, e, on: on, spoken: true);
  return isPlanned(e, ledger.today) ? '${StatusWords.planned}，$detail' : detail;
}

String _detailOf(Ledger ledger, Entry e, {String? on, bool spoken = false}) {
  final account = ledger.account(e.account).name;
  final here = e.account == on;
  final split = e.parts.length > 1;
  final shop = _shopOf(e);
  final named = shop.isNotEmpty && shop == entryName(e);
  final shares = '${e.holding} · ${countOf(e.shares, CountUnit.shares)}';
  return switch (e.type) {
    EntryType.transfer => '$account → ${ledger.account(e.to ?? '').name}',
    EntryType.buy ||
    EntryType.sell => spoken && !here ? '$shares · $account' : shares,
    // The shares are where the amount is.
    EntryType.dividend when _onlyShares(e) => '${e.holding} · ${_shareWord(e)}',
    EntryType.dividend when e.shares < 0 =>
      '${e.holding} · ${_shareWord(e)} ${countOf(-e.shares, CountUnit.shares)}',
    EntryType.dividend when e.shares > 0 =>
      '${e.holding} · ${_shareWord(e)} ${countOf(e.shares, CountUnit.shares)}',
    _ when e.isRefund => switch (ledger.entries.byId(e.refundOf!)) {
      final original? =>
        spoken
            ? '${Words.refund}，原：${original.title}'
            : '${Words.refund} · 原：${original.title}',
      null =>
        spoken ? '${Words.refund}，$account' : '${Words.refund} · $account',
    },
    _ => _paidWith(
      e,
      [
        if (shop.isNotEmpty && !named) shop,
        if (split)
          '${e.category} 等 ${e.parts.length} 類'
        else if (spoken || named)
          e.category,
        if (e.installments > 1) countOf(e.installments, CountUnit.periods),
        if (!here) account,
      ],
      spoken: spoken,
      planned: isPlanned(e, ledger.today),
    ),
  };
}

/// [parts], the account last, with the tags of [e]: all of them to a
/// screen reader; on the screen two things a line, so a tag stands beside
/// the last alone, what came before being told by the name, the icon and
/// its colour (A56, F54). A [planned] one has 預定 for its second.
String _paidWith(
  Entry e,
  List<String> parts, {
  required bool spoken,
  required bool planned,
}) {
  final tags = _tagsOf(e);
  if (tags == null || (planned && !spoken)) return parts.join(' · ');
  return [if (spoken) ...parts else ?parts.lastOrNull, tags].join(' · ');
}

/// The tags of [e] as its row says them, the first and how many more:
/// 「#東京」, 「#東京 +1」 (A56, F54). 發票 is left out: every scanned one
/// has it. Null when there are none.
String? _tagsOf(Entry e) {
  final tags = [
    for (final t in e.tags)
      if (t != Words.invoice) t,
  ];
  return switch (tags) {
    [] => null,
    [final only] => '#$only',
    [final first, ...final rest] => '#$first +${rest.length}',
  };
}
