import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/ledger_captures.dart';

void main() {
  test('of long words only the beginning is kept, no letter cut in two', () {
    expect(cutShort('早' * 500), '早' * 500);
    expect(cutShort('早' * 501), '早' * 500);
    expect(cutShort('😀' * 501), '😀' * 500);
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

    test('a mark of its own in the words stays one', () {
      expect(
        textOfPage('<td>1 < 2</td><td><3</td><p>4 > 3</p>'),
        '1 < 2\t<3\t4 > 3',
      );
    });

    test('what is never closed hides nothing but itself', () {
      expect(textOfPage('<!-- 一<p>二</p>三'), '二\n三');
      expect(textOfPage('<style>一<p>二</p>三'), '一二\n三');
      expect(textOfPage('一<p'), '一<p');
      expect(textOfPage('<title>一<title>二</title>三<!--'), '三<!--');
    });

    test('one made to be slow is read over once, as any other', () {
      final watch = Stopwatch()..start();
      for (final bit in [
        '<', '<!--', '<style>', '<title', '</p ', '<br ', '</style ', //
        '&', '&a', '&#1', '\u3000', '<td>', '</td>', '<!-->', '<a <',
      ]) {
        textOfPage(bit * (400000 ~/ bit.length));
      }
      // A moment; read over again from every mark, minutes for each.
      expect(watch.elapsed, lessThan(const Duration(seconds: 20)));
    });

    test('spaces of any kind are one, and an empty line none', () {
      expect(textOfPage(' 一\u3000\u00a0 二\t三 <p> </p><p>&nbsp;</p>'), '一 二 三');
      expect(textOfPage(''), '');
    });
  });
}
