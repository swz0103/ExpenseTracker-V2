import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/ledger_captures.dart';

void main() {
  test('the address of a sender, with or without a name', () {
    expect(mailAddress('某銀行 <Card@Bank.Example>'), 'card@bank.example');
    expect(mailAddress('"A <b>" <c@d.example>'), 'b');
    expect(mailAddress(' Card@Bank.example '), 'card@bank.example');
    expect(mailAddress(''), '');
  });

  group('the words of a page', () {
    test('a line for each row and paragraph, cells a tab apart', () {
      expect(
        textOfPage(
          '<table><tr><th>金額</th><td>NT\$75</td></tr>\r\n'
          '<TR><td>商家</td>\n<td>早餐\n店</td></TR ></table>'
          '<p>第一段<br>換行<BR />再換</p><div>最後</div>',
        ),
        '金額\tNT\$75\n商家\t早餐 店\n第一段\n換行\n再換\n最後',
      );
      expect(
        textOfPage('<ul><li>一</li><li>二</li></ul><h1>大</h1><h6>小</h6>尾'),
        '一\n二\n大\n小\n尾',
      );
    });

    test('a cell left blank keeps the others in their columns', () {
      expect(
        textOfPage(
          '<tr><td> </td><td>二</td><td>&nbsp;</td><td>四</td><td></td></tr>'
          '<tr><td></td><td> </td></tr><tr><td>一</td></tr>',
        ),
        '\t二\t\t四\n一',
      );
    });

    test('nothing of its styles, scripts, head or remarks', () {
      expect(
        textOfPage(
          '<html><head><title>名</title><style>p{}</style></head>'
          '<!-- 不看\n這個 --><body><STYLE type="a">x\n</STYLE >看'
          '<script>a<b</script>這個<header>也看</header></body></html>',
        ),
        '看這個也看',
      );
    });

    test('its entities as the characters they stand for', () {
      expect(
        textOfPage('a&nbsp;&amp;&lt;&gt;&quot;&apos;&#20803;&#x5143;&#X5143;'),
        'a &<>"\'元元元',
      );
      // One entity read once: an ampersand written out stays one.
      expect(textOfPage('&amp;lt;'), '&lt;');
      expect(
        textOfPage('&unknown; &#99999999999999999999; &#1114112; R&D'),
        '&unknown; &#99999999999999999999; &#1114112; R&D',
      );
    });

    test('spaces of any kind are one, and an empty line none', () {
      expect(textOfPage(' 一\u3000\u00a0 二\t三 <p> </p><p>&nbsp;</p>'), '一 二 三');
      expect(textOfPage(''), '');
    });
  });
}
