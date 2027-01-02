import 'package:ledger_captures/ledger_captures.dart';

/// One purchase of 國泰世華's daily mail as a test needs it, made up:
/// NT\$160 on 20 December 2026 at 16:19, the shop not named.
typedef Bought = ({
  String amount,
  String day,
  String minute,
  String shop,
  String kind,
});

Bought bought({
  String amount = r'NT$160',
  String day = '2026/12/20',
  String minute = '16:19',
  String shop = '&nbsp;',
  String kind = '餐飲',
}) => (amount: amount, day: day, minute: minute, shop: shop, kind: kind);

/// The page of 國泰世華's daily mail, laid out as the bank does: a card's
/// digits, then for each of its purchases a table of two heads and two
/// rows; its remarks last.
String cathayPage(List<(String card, List<Bought>)> cards) =>
    '''
<html><head><title>【國泰世華銀行】信用卡繳款入帳彙整通知</title>
<style>td { color: #333 }</style></head><body>
<table><tr><td>消費彙整通知</td></tr></table>
<table><tr><td>感謝您使用國泰世華銀行信用卡，您最新的消費授權紀錄如下：</td></tr></table>
${[
      for (final (card, all) in cards) '''
<table><tbody><tr><td>卡號後4碼：&nbsp;$card</td></tr></tbody></table>
<!--詳細內文 space--><table><tbody><tr><td></td></tr></tbody></table>
${[for (final b in all) '''
<table><tbody>
<tr><td>卡別</td><td>行動卡號後4碼</td><td>授權日期</td><td>授權時間</td><td>消費地區</td></tr>
<tr>
  <td>正卡</td>
  <td> </td><td>${b.day}</td><td>${b.minute}</td><td>TW</td></tr>
<tr><td colspan="2">消費金額</td><td>商店名稱</td><td>消費類別</td><td>備註</td></tr>
<tr><td colspan="2">${b.amount}</td><td>${b.shop}</td><td>${b.kind}</td><td>&nbsp;</td></tr>
</tbody></table>
<table><tbody><tr><td></td></tr></tbody></table>
'''].join()}''',
    ].join()}
<table><tr><td>註一：「商店名稱」欄位需為本行簽約之特約商店方可顯示。</td></tr></table>
</body></html>
''';

/// The mail that page came in.
Mail cathayMail(
  List<(String card, List<Bought>)> cards, {
  String id = 'm1',
  String from = 'service@pxbillrc01.cathaybk.com.tw',
  String subject = '國泰世華銀行消費彙整通知（請勿直接回覆）',
  bool verified = true,
}) => Mail(
  id: id,
  from: from,
  at: DateTime.utc(2026, 12, 21, 15, 3),
  subject: subject,
  verified: verified,
  text: textOfPage(cathayPage(cards)),
);
