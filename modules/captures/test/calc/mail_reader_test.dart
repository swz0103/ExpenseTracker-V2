import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/ledger_captures.dart';
import 'package:ledger_entries/model/capture.dart';

import '../support/cathay_mail.dart';

/// What a bank's mail is read as.
void main() {
  const reader = MailReader.cathayMail;

  test('國泰世華: every purchase of the day, each on its own card', () {
    final all = reader.purchasesIn(
      cathayMail([
        ('1234', [bought(amount: r'NT$60', minute: '9:05', shop: '早餐店')]),
        (
          '5678',
          [
            bought(amount: r'NT$12,345', shop: 'GOOGLE*COM GLOBAL', kind: '線上'),
            bought(),
          ],
        ),
      ]),
    );
    expect(
      [for (final c in all) (c.id, c.amount, c.lastFour, c.merchant, c.kind)],
      [
        ('m1.0', 60, '1234', '早餐店', '餐飲'),
        ('m1.1', 12345, '5678', 'GOOGLE*COM GLOBAL', '線上'),
        ('m1.2', 160, '5678', '', '餐飲'),
      ],
    );
    expect(all.first.at, DateTime.utc(2026, 12, 20, 9, 5));
    expect(all.last.at, DateTime.utc(2026, 12, 20, 16, 19));
    expect(all.last.sources, [const CaptureSource('m1.2', 'cathayMail')]);
    expect(all.map((c) => c.text), everyElement(isNull));
    expect(all.map((c) => c.state), everyElement(CaptureState.waiting));
  });

  test('two alike in one mail are two purchases', () {
    final [one, two] = reader.purchasesIn(
      cathayMail([
        ('1234', [bought(), bought()]),
      ]),
    );
    expect(one.id, isNot(two.id));
    expect(one.sameAs(two), isFalse);
  });

  test("a purchase the phone's notice told of too is the same", () {
    final notice = captureFrom(
      Notice(
        id: 'n1',
        from: NoticeReader.cathay.app,
        at: DateTime.utc(2026, 12, 20, 16, 20),
        text:
            r'【刷卡通知】金額NT$160元 卡號末四碼1234於 2026/12/20 '
            '16:19在ＡＢＣ早餐店刷卡，點擊查看消費明細',
      ),
    );
    final mail = reader
        .purchasesIn(
          cathayMail([
            ('1234', [bought(shop: 'ＡＢＣ早餐店')]),
          ]),
        )
        .single;
    expect(notice.sameAs(mail), isTrue);
    // By one name, however wide either wrote its letters.
    expect((notice.merchant, mail.merchant), ('ABC早餐店', 'ABC早餐店'));
    expect(notice.heardAs(mail).kind, '餐飲');
  });

  test('columns are told by their heads, not their places', () {
    final read = reader.purchasesIn(
      Mail(
        id: 'm1',
        from: '',
        at: DateTime.utc(2026, 12, 21),
        subject: '',
        text:
            '卡號後4碼：1234\n'
            '授權時間\t新的\t授權日期\n16:19\tx\t2026/12/20\n'
            '商店名稱\t消費金額\n早餐店\tNT\$ 75\n'
            '其他\t的字\n',
      ),
    );
    expect((read.single.amount, read.single.merchant), (75, '早餐店'));
    expect((read.single.kind, read.single.lastFour), (null, '1234'));
  });

  test('one in words not known is kept as written, the rest read', () {
    for (final (odd, words) in [
      (bought(amount: r'US$12.99'), r'正卡 2026/12/20 16:19 TW US$12.99 餐飲'),
      (bought(amount: r'NT$-160'), r'正卡 2026/12/20 16:19 TW NT$-160 餐飲'),
      (bought(amount: r'NT$0'), r'正卡 2026/12/20 16:19 TW NT$0 餐飲'),
      // More than an entry may be.
      (
        bought(amount: r'NT$99,999,999,999'),
        r'正卡 2026/12/20 16:19 TW NT$99,999,999,999 餐飲',
      ),
      (bought(day: '2026/02/30'), r'正卡 2026/02/30 16:19 TW NT$160 餐飲'),
      (bought(day: '12/20'), r'正卡 12/20 16:19 TW NT$160 餐飲'),
      (bought(minute: '16:60'), r'正卡 2026/12/20 16:60 TW NT$160 餐飲'),
      (bought(minute: '下午'), r'正卡 2026/12/20 下午 TW NT$160 餐飲'),
    ]) {
      final [good, kept] = reader.purchasesIn(
        cathayMail([
          ('1234', [bought(), odd]),
        ]),
      );
      expect(good.amount, 160);
      expect(kept.text, words);
      expect((kept.id, kept.amount, kept.merchant), ('m1.1', 0, ''));
      expect(kept.at, DateTime.utc(2026, 12, 21, 15, 3));
      expect(kept.sources, [const CaptureSource('m1.1', 'cathayMail')]);
    }
  });

  test('a purchase cut short after its first rows is kept as written', () {
    final read = reader.purchasesIn(
      Mail(
        id: 'm1',
        from: '',
        at: DateTime.utc(2026, 12, 21),
        subject: '消費彙整通知',
        text: '授權日期\t授權時間\n2026/12/20',
      ),
    );
    expect((read.single.text, read.single.lastFour), ('2026/12/20', null));
  });

  test('a mail laid out anew is told by its subject, once', () {
    final read = reader.purchasesIn(cathayMail([]));
    expect(read.single.text, '國泰世華銀行消費彙整通知（請勿直接回覆）');
    expect(read.single.id, 'm1.0');
    final not = reader.unreadable('m2', DateTime.utc(2026, 12, 21));
    expect((not.id, not.text), ('m2.0', '消費彙整通知'));
    expect(not.at, DateTime.utc(2026, 12, 21));
  });

  test("the mail of a purchase is told by its source, no other reader's", () {
    expect(reader.mailOf(const CaptureSource('m1.12', 'cathayMail')), 'm1');
    expect(reader.mailOf(const CaptureSource('m1.12', 'cathay')), isNull);
  });

  test("the search is for the bank's own mails, thrown away or not", () {
    expect(
      reader.searchSince(DateTime.utc(2026, 12, 14)),
      'in:anywhere -in:spam from:cathaybk.com.tw subject:消費彙整通知 '
      'after:1797206400',
    );
  });

  test('a mail found is read only when it is one', () {
    bool reads({String? from, String? subject}) => reader.reads(
      cathayMail(
        [],
        from: from ?? 'a@cathaybk.com.tw',
        subject: subject ?? '消費彙整通知',
      ),
    );
    expect(reads(), isTrue);
    expect(reads(from: 'a@mail.cathaybk.com.tw'), isTrue);
    expect(reads(from: 'a@notcathaybk.com.tw'), isFalse);
    expect(reads(from: 'a@cathaybk.com.tw.example'), isFalse);
    expect(reads(subject: '信用卡電子帳單'), isFalse);
  });

  test('a source is told by its reader, no two by one name', () {
    expect(sourceLabel('cathayMail'), '國泰世華信件');
    final names = [
      for (final r in NoticeReader.values) r.name,
      for (final r in MailReader.values) r.name,
    ];
    expect(names.toSet(), hasLength(names.length));
  });
}
