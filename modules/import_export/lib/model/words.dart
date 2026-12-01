import 'package:ledger_entries/model.dart' show AccountKind;

// The import and export module's words (B9): what 掃發票 says, the words
// a file's account names and merchants are told by, and an invoice
// note's.

/// What 掃發票 says of the invoice read: a code that is not the left one,
/// one already kept, the items still on the right code, and an invoice
/// filled from its left code alone when the right one could not be read.
abstract final class InvoiceMessages {
  /// A code read that is not a paper e-invoice's left one.
  static const notLeft = '這不是電子發票左邊的 QR Code，請掃左邊那個';

  /// The left code says more items are on the right one.
  static const scanRight = '還有品項在右邊的 QR Code，請再掃一次';

  /// The right code was not read: the items it carries are not known.
  static const itemsUnread = '品項未讀到';

  /// Before the seller's tax id in the note.
  static const seller = '統編';

  /// Said when the form was filled from the left code alone (D30).
  static const filledWithoutItems =
      '$itemsUnread：已用左邊的 QR Code 填入金額、日期、賣方統編與發票號碼，可以再修改';

  /// An invoice already in the book.
  static String recorded(String number) => '發票 $number 已經記過了';
}

// Exception to ledger words: the categories a merchant's name hints at
// are the book's own words.

/// Words that tell a merchant's category when the book has not seen it.
const merchantHints = {
  '交通通勤': ['加油', '中油', '台塑', '停車', '捷運', '高鐵', '台鐵', '客運', 'Uber'],
  '飲食日常': ['7-ELEVEN', '統一超商', '全家', '萊爾富', '咖啡', '餐', '麵', '飯', '食品'],
  '居家生活': ['全聯', '家樂福', '大潤發', '屈臣氏', '康是美', '寶雅', 'IKEA'],
  '購物休閒': ['MOMO', 'PChome', '蝦皮', '誠品', '影城', '百貨'],
};

/// Between an invoice note's first item and how many there were:
/// 「拿鐵 等 2 項」.
const invoiceAndMore = '等';

/// The words an account named in an imported file is told by, in the
/// order they are tried, and the kind each says (review 53 7): a debit
/// card is the bank's, 信用卡 is a card whatever brand is before it; a
/// name ending in [importCardEnding] is a card; anything else a bank.
const importAccountKindWords = <(List<String>, AccountKind)>[
  (['現金', '零錢'], AccountKind.cash),
  (['金融卡', '簽帳卡'], AccountKind.bank),
  (['信用卡'], AccountKind.card),
  // Exception to shared words: the words a name is told by, as written.
  (['悠遊', '一卡通', 'Pay', 'pay', '錢包', '支付'], AccountKind.wallet),
  (['貸款', '房貸', '車貸', '信貸'], AccountKind.loan),
  // Exception to shared words: the words a name is told by, as written.
  (['代墊', '應收', '借出'], AccountKind.receivable),
];

/// What a card's name ends in, tried after [importAccountKindWords]'s
/// wallets and before its loans: 國泰世華卡.
const importCardEnding = '卡';
