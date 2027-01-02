import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/ledger_captures.dart';

/// Who a mail is from, and whether that is more than its own word.
void main() {
  group('the address', () {
    test('with or without a name', () {
      for (final (from, address) in [
        ('某銀行 <Card@Bank.Example>', 'card@bank.example'),
        ('"某銀行" <card@bank.example>', 'card@bank.example'),
        (' Card@Bank.example ', 'card@bank.example'),
        ('card@bank.example (某銀行)', 'card@bank.example'),
        ('某銀行 (信用卡 (一部)) <card@bank.example> (service)', 'card@bank.example'),
        ('某銀行, 信用卡 <card@bank.example>', 'card@bank.example'),
        (
          '=?UTF-8?B?5p+Q6YqA6KGM?=\r\n <card@bank.example>',
          'card@bank.example',
        ),
        ('< card@bank.example >', 'card@bank.example'),
        ('', ''),
      ]) {
        expect(mailAddress(from), address, reason: from);
      }
    });

    test('is never what stands in the name', () {
      for (final from in [
        '"某銀行 <card@bank.example>" <a@else.example>',
        r'"某\"銀行 <card@bank.example>" <a@else.example>',
        '某銀行 <card@bank.example> <a@else.example>',
        'card@bank.example <a@else.example>',
        '<a@else.example> (某銀行 <card@bank.example>)',
        r'<a@else.example> (某 \) <card@bank.example>)',
        // A mark never closed is one letter of the name.
        '某"銀行 <card@bank.example> <a@else.example>',
        '某(銀行 <card@bank.example> <a@else.example>',
      ]) {
        expect(mailAddress(from), 'a@else.example', reason: from);
      }
    });
  });

  group('verified', () {
    const bank = '某銀行 <card@mail.bank.example>';

    /// As Gmail writes it, on lines of its own.
    const gmail =
        'mx.google.com;\r\n'
        '       dkim=pass header.i=@mail.bank.example header.s=k1 '
        'header.b="aB/3+dEf";\r\n'
        '       spf=pass (google.com: domain of card@mail.bank.example '
        'designates 192.0.2.1 as permitted sender) '
        'smtp.mailfrom=card@mail.bank.example;\r\n'
        '       dmarc=pass (p=QUARANTINE sp=QUARANTINE dis=NONE) '
        'header.from=mail.bank.example';

    bool verified(List<String> results, {List<String> from = const [bank]}) =>
        senderOf([
          (name: 'Delivered-To', value: 'me@gmail.example'),
          for (final value in results)
            (name: 'Authentication-Results', value: value),
          for (final value in from) (name: 'From', value: value),
          (name: 'Subject', value: 'dmarc=pass'),
        ]).verified;

    test('by what Gmail wrote over it', () {
      expect(verified([gmail]), isTrue);
      expect(
        senderOf([
          (name: 'authentication-RESULTS', value: gmail),
          (name: 'FROM', value: bank),
        ]),
        (address: 'card@mail.bank.example', verified: true),
      );
    });

    test('in any way RFC 8601 lets it be written', () {
      for (final result in [
        'mx.google.com; dmarc=pass header.from=mail.bank.example',
        // By the rule of the domain it is a part of.
        'mx.google.com; dmarc=pass header.from=bank.example',
        'MX.Google.com 1; DMARC=Pass header.From=Mail.Bank.Example',
        'mx.google.com;dmarc/1=pass header.from=mail.bank.example;',
        ' mx.google.com\r\n\t; dmarc = pass header.from = mail.bank.example ',
        '(by (us)) mx.google.com (1) ; dmarc (v) = (w) pass '
            'header (x) . (y) from=(z)mail.bank.example',
        'mx.google.com; dmarc=pass reason="a; dmarc=fail" '
            'header.from="mail.bank.example"',
        r'mx.google.com; dmarc=pass (a\)b) header.from=mail.bank.example',
        'mx.google.com; dmarc=pass policy.dmarc=none '
            'header.from=card@mail.bank.example',
      ]) {
        expect(verified([result]), isTrue, reason: result);
      }
    });

    test('not without a pass for that very domain', () {
      for (final result in [
        '',
        'mx.google.com',
        'mx.google.com; none',
        'mx.google.com; spf=pass smtp.mailfrom=mail.bank.example',
        'mx.google.com; dkim=pass header.i=@mail.bank.example',
        'mx.google.com; dmarc=fail header.from=mail.bank.example',
        'mx.google.com; dmarc=bestguesspass header.from=mail.bank.example',
        'mx.google.com; dmarc=pass',
        'mx.google.com; dmarc=pass header.from=',
        'mx.google.com; dmarc=pass header.from=else.example',
        'mx.google.com; dmarc=pass header.from=ank.example',
        'mx.google.com; dmarc=pass header.from=a.mail.bank.example',
        'mx.google.com; dmarc=pass header.from=else.example '
            'header.from=mail.bank.example',
        'mx.google.com; xdmarc=pass header.from=mail.bank.example',
      ]) {
        expect(verified([result]), isFalse, reason: result);
      }
    });

    test('not by what a part of the results only quotes', () {
      const pass = 'dmarc=pass header.from=mail.bank.example';
      for (final result in [
        'mx.google.com; spf=pass ($pass) smtp.mailfrom=a@else.example',
        'mx.google.com; spf=pass (domain of a; $pass) smtp.mailfrom=a',
        'mx.google.com; spf=pass smtp.mailfrom="a; $pass"@else.example',
        'mx.google.com; spf=pass smtp.mailfrom="a\\"; $pass"@else.example',
        // Two say so, and only one of them can be Gmail's.
        'mx.google.com; $pass; dmarc=fail header.from=mail.bank.example',
        'mx.google.com; $pass; $pass',
      ]) {
        expect(verified([result]), isFalse, reason: result);
      }
    });

    test("not by another's word, or one under Gmail's", () {
      const pass = 'dmarc=pass header.from=mail.bank.example';
      const fail = 'mx.google.com; dmarc=fail header.from=mail.bank.example';
      for (final results in [
        <String>[],
        ['mx.else.example; $pass'],
        ['xmx.google.com; $pass'],
        ['(mx.google.com) else.example; $pass'],
        [fail, 'mx.google.com; $pass'],
        ['mx.google.com', 'mx.google.com; $pass'],
        ['mx.else.example; $pass', 'mx.google.com; $pass'],
      ]) {
        expect(verified(results), isFalse, reason: '$results');
      }
      expect(
        senderOf([
          (name: 'ARC-Authentication-Results', value: 'i=1; $gmail'),
          (name: 'X-Authentication-Results', value: gmail),
          (name: 'From', value: bank),
        ]).verified,
        isFalse,
      );
    });

    test('not for a mail of two senders, or none', () {
      expect(verified([gmail], from: [bank, 'a <a@else.example>']), isFalse);
      expect(verified([gmail], from: [bank, bank]), isFalse);
      expect(verified([gmail], from: []), isFalse);
      expect(verified([gmail], from: ['']), isFalse);
    });
  });

  test('headers of any length are read over once', () {
    final watch = Stopwatch()..start();
    for (final long in ['"', '(', '<', r'\"', r'"\', ' =', ' ', ';', '((a)']) {
      senderOf([
        (
          name: 'Authentication-Results',
          value: 'mx.google.com${long * 200000}',
        ),
        (name: 'From', value: long * 200000),
      ]);
    }
    expect(watch.elapsed, lessThan(const Duration(seconds: 10)));
  });
}
