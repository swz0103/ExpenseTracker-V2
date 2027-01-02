import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/ledger_captures.dart';
import 'package:ledger_entries/model/capture.dart';

import '../support/bill_pdf.dart';
import '../support/cathay_mail.dart';
import '../support/fake_book.dart';
import '../support/invoice_mail.dart';

/// What a bank's mail is read as.
void main() {
  const reader = MailReader.cathayMail;
  List<Capture>? readBy(
    MailReader reader,
    Mail mail, {
    CapturesBook? book,
    String? password,
  }) => reader
      .read(mail, (
        noteOf: (items, number) => [...items, '發票 $number'].join(' '),
        inflate: zlib.decode,
        billPassword: password,
      ))
      ?.newIn(book ?? FakeBook());
  List<Capture> purchasesIn(Mail mail) => readBy(reader, mail)!;

  test('國泰世華: every purchase of the day, each on its own card', () {
    final all = purchasesIn(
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
    final [one, two] = purchasesIn(
      cathayMail([
        ('1234', [bought(), bought()]),
      ]),
    );
    expect(one.id, isNot(two.id));
    expect(one.sameAs(two, const CardDigits([])), isFalse);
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
    final mail = purchasesIn(
      cathayMail([
        ('1234', [bought(shop: 'ＡＢＣ早餐店')]),
      ]),
    ).single;
    expect(notice.sameAs(mail, const CardDigits([])), isTrue);
    // By one name, however wide either wrote its letters.
    expect((notice.merchant, mail.merchant), ('ABC早餐店', 'ABC早餐店'));
    expect(notice.heardAs(mail).kind, '餐飲');
  });

  test('columns are told by their heads, not their places', () {
    final read = purchasesIn(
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
      final [good, kept] = purchasesIn(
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
    final read = purchasesIn(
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
    final read = purchasesIn(cathayMail([]));
    expect(read.single.text, '國泰世華銀行消費彙整通知（請勿直接回覆）');
    expect(read.single.id, 'm1.0');
    final not = reader.unreadable('m2', DateTime.utc(2026, 12, 21));
    expect((not.id, not.text), ('m2.0', '消費彙整通知'));
    // It did not come, and neither did who it is from.
    expect(not.unverified, isTrue);
    expect(not.at, DateTime.utc(2026, 12, 21));
  });

  test("all of a mail that may not be the bank's says so, and is read as any "
      'other', () {
    final read = purchasesIn(
      cathayMail([
        ('1234', [bought(), bought(amount: r'US$12.99')]),
      ], verified: false),
    );
    expect(
      [for (final c in read) (c.amount, c.unverified)],
      [(160, true), (0, true)],
    );
    final own = purchasesIn(
      cathayMail([
        ('1234', [bought()]),
      ]),
    );
    expect(own.single.unverified, isFalse);
    expect(
      purchasesIn(cathayMail([], verified: false)).single.unverified,
      isTrue,
    );
  });

  test('no more than five hundred are taken of one mail, the rest told of in '
      'one line', () {
    List<Capture> of(int count) =>
        purchasesIn(cathayMail([('1234', List.filled(count, bought()))]));
    expect(of(500).map((c) => c.text), everyElement(isNull));
    final read = of(1700);
    expect(read, hasLength(501));
    expect({for (final c in read) c.id}, hasLength(501));
    expect((read.last.text, read.last.amount), ('這封信還有 1,200 筆沒列出', 0));
  });

  test('words longer than any shop has are kept by their beginning', () {
    final read = purchasesIn(
      cathayMail([
        ('1234', [bought(shop: '早' * 501), bought(shop: '早' * 500)]),
      ]),
    );
    expect((read.first.amount, read.first.text?.length), (0, 500));
    expect((read.last.amount, read.last.merchant), (160, '早' * 500));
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

  group('財政部: the e-invoices of the month', () {
    const ministry = MailReader.invoiceMail;
    List<Capture> invoicesIn(String file) =>
        readBy(ministry, invoiceMail(file))!;

    test('each with its day, its shop and what was bought', () {
      final all = invoicesIn(
        invoiceFile([
          (day: '20261120', shop: '某某書店', number: 'AB00000002', sum: '380'),
          (day: '20261105', shop: '早餐店', number: 'AB00000001', sum: '1,065'),
        ]),
      );
      expect(
        [for (final c in all) (c.id, c.amount, c.merchant, c.invoice)],
        [
          ('i1.0', 1065, '早餐店', '拿鐵 御飯糰 發票 AB00000001'),
          ('i1.1', 380, '某某書店', '拿鐵 御飯糰 發票 AB00000002'),
        ],
      );
      expect(all.first.at, DateTime.utc(2026, 11, 5));
      expect(all.first.sources, [const CaptureSource('i1.0', 'invoiceMail')]);
      expect(all.map((c) => (c.lastFour, c.text)), everyElement((null, null)));
    });

    test('one voided, given away or told twice is none; one that cannot be '
        'read is kept by its shop and number', () {
      final read = invoicesIn(
        invoiceFile([
          (day: '20261105', shop: '甲', number: 'AB00000001', sum: '65'),
          (day: '20261105', shop: '甲', number: 'AB00000001', sum: '65'),
          (day: '20261106', shop: '乙', number: 'AB00000002', sum: '0'),
          (day: '20261106', shop: '丙', number: 'AB00000003', sum: '40|作廢'),
          (day: '20261131', shop: '丁', number: 'AB00000004', sum: '40'),
          (day: '20261107', shop: '戊', number: 'AB00000005', sum: '四十'),
        ]),
      );
      expect(
        [for (final c in read) (c.merchant, c.text)],
        [('甲', null), ('', '丁 AB00000004'), ('', '戊 AB00000005')],
      );
      expect(read.last.invoice, isNull);
    });

    test('a file of none tells nothing; one laid out anew, or none at all, '
        'is told by the subject', () {
      expect(invoicesIn(invoiceFile([])), isEmpty);
      for (final file in ['', '日期,店名\r\n20261105,甲\r\n']) {
        expect(invoicesIn(file).single.text, '財政部 消費發票彙整通知');
      }
    });

    test('its file is what is read, and the last one is looked for from '
        'longer ago', () {
      expect((ministry.file, reader.file), ('.csv', null));
      expect(ministry.reads(invoiceMail('')), isTrue);
      expect(reader.reads(invoiceMail('')), isFalse);
      // The seven days the others are read from, and these: any month.
      expect(
        ministry.before + const Duration(days: 7),
        greaterThanOrEqualTo(const Duration(days: 31)),
      );
      expect(reader.before, Duration.zero);
    });
  });

  group('國泰世華: the bill of the month', () {
    const bank = MailReader.cathayBill;
    Mail billMail(List<int> file) => Mail(
      id: 'b1',
      from: 'service@pxbillrc01.cathaybk.com.tw',
      at: DateTime.utc(2026, 12, 9, 11, 7),
      subject: '國泰世華銀行信用卡2026年12月電子帳單',
      file: file,
    );
    final pages = billPages([
      billRow('12/05', '早餐店', '75'),
      billRow('12/06', '測試書店', '380'),
    ], total: '455');

    test('is asked about for what the book does not have, by its place', () {
      final book = FakeBook([], [written('e', day: 5)]);
      final read = readBy(
        bank,
        billMail(billPdf(pages)),
        book: book,
        password: 'A123456789',
      )!;
      expect((read.single.id, read.single.merchant), ('b1.1', '測試書店'));
      expect(read.single.sources, [const CaptureSource('b1.1', 'cathayBill')]);
      expect(bank.mailOf(read.single.sources.single), 'b1');
    });

    test('of more lines than are taken is told of by how many are left', () {
      final read = readBy(
        bank,
        billMail(
          billPdf(
            billPages([
              for (var i = 1; i <= 520; i++) billRow('12/05', '早餐店', '$i'),
            ], total: '1'),
          ),
        ),
        password: 'A123456789',
      )!;
      expect(read, hasLength(501));
      expect(read[499].amount, 500);
      expect(read.last.text, '這封信還有 20 筆沒列出');
    });

    test('stays shut without its password', () {
      for (final password in [null, 'B123456789']) {
        expect(
          readBy(bank, billMail(billPdf(pages)), password: password),
          isNull,
        );
      }
    });

    test('tells whether its password opened it', () {
      for (final (file, unlocked) in [
        (billPdf(pages), true),
        (billPdf(pages, password: null), false),
        (
          billPdf([
            [(40, 700, '綜合對帳單', 50)],
          ]),
          true,
        ),
        (const <int>[], false),
      ]) {
        final read = bank.read(billMail(file), (
          noteOf: (items, number) => number,
          inflate: zlib.decode,
          billPassword: 'A123456789',
        ));
        expect(read!.unlocked, unlocked);
      }
    });

    test('laid out anew, or none at all, is told by its subject', () {
      for (final file in [
        const <int>[],
        billPdf([
          [(40, 700, '綜合對帳單', 50)],
        ], password: null),
      ]) {
        expect(
          readBy(bank, billMail(file))!.single.text,
          '國泰世華銀行信用卡2026年12月電子帳單',
        );
      }
    });

    test('is a mail of its own, looked for after the others', () {
      expect(bank.reads(billMail(const [])), isTrue);
      expect(reader.reads(billMail(const [])), isFalse);
      expect(bank.reads(cathayMail([])), isFalse);
      expect((bank.file, bank.locked), ('.pdf', true));
      expect(
        [
          for (final other in MailReader.values)
            if (other.locked) other,
        ],
        [MailReader.values.last],
      );
      expect(
        bank.before + const Duration(days: 7),
        greaterThanOrEqualTo(const Duration(days: 31)),
      );
    });
  });

  test('a source is told by its reader, no two by one name', () {
    expect(sourceLabel('cathayMail'), '國泰世華信件');
    expect(sourceLabel('invoiceMail'), '財政部載具信');
    final names = [
      for (final r in NoticeReader.values) r.name,
      for (final r in MailReader.values) r.name,
    ];
    expect(names.toSet(), hasLength(names.length));
  });
}
