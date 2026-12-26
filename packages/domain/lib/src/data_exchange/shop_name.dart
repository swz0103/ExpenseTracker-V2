import 'package:core/money/typed_text.dart' show halfWidth, plainText;

/// What the shop [told] of is called: its Latin letters and figures, often
/// full-width in a bank's words, the plain ones a person would type, and of
/// a company's registered name only the name.
///
/// An e-invoice names its seller in full, branch and all
/// (某某商店股份有限公司第一分公司), and 國泰世華 cuts a name off at 13
/// characters, often in the middle of 股份有限公司 (2026-12-25). What the
/// company is and all after it goes, whole or cut, and so does the land a
/// foreign one is of (新加坡商). A name that would be left with one
/// character or none is kept as told. The same name twice over is itself.
String shopName(String told) {
  final name = halfWidth(plainText(told)).trim();
  final company = _company.firstMatch(name) ?? _cutOff.firstMatch(name);
  if (company == null) return name;
  final short = name
      .substring(0, company.start)
      .replaceFirst(_foreign, '')
      .trim();
  return short.length < _least ? name : short;
}

const _least = 2;

final _company = RegExp(r'(?:股份)?有限公司|\(股\)公司');

/// The start of 股份有限公司 or 有限公司 at the end of a name cut off there,
/// two characters of it at least.
final _cutOff = RegExp(r'(?:股份(?:有(?:限公?)?)?|有限公?)$');

final _foreign = RegExp(
  '^(?:美|日|英|港|德|法|韓|荷|澳|瑞士|瑞典|新加坡|馬來西亞|香港|薩摩亞|'
  '(?:英屬)?(?:維京群島|開曼群島|百慕達))商',
);
