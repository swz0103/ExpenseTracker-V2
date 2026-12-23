import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/ledger_captures.dart';
import 'package:ledger_entries/model/capture.dart';

/// What a bank's notice is read as.
void main() {
  final came = DateTime.utc(2026, 12, 20, 16, 54);

  Capture read(String text, {String? from}) => captureFrom(
    Notice(
      id: 'n1',
      from: from ?? NoticeReader.cathay.app,
      at: came,
      text: text,
    ),
  );

  /// The sample a person gave (docs/ui-redesign/auto-import-samples.md).
  String told({
    String amount = r'NT$75元',
    String card = '1234',
    String when = '2026/12/20 16:53',
    String shop = 'GOOGLE*YOUTUBE MEMBER',
  }) => '【刷卡通知】金額$amount 卡號末四碼$card於 $when在$shop刷卡，點擊查看消費明細';

  test('國泰世華: how much, which card, when and where', () {
    final c = read(told());
    expect((c.id, c.entryId), ('n1', 'capture-n1'));
    expect(c.amount, 75);
    expect(c.lastFour, '1234');
    expect(c.at, DateTime.utc(2026, 12, 20, 16, 53));
    expect(c.merchant, 'GOOGLE*YOUTUBE MEMBER');
    expect(c.text, isNull);
    expect(c.state, CaptureState.waiting);
    expect(c.sources, [const CaptureSource('n1', 'cathay')]);
  });

  test('the amount with its commas, a day of one figure, a shop with 在', () {
    final c = read(
      told(amount: r'NT$12,345元', when: '2026/1/5 9:07', shop: '自在軒 在地店'),
    );
    expect(c.amount, 12345);
    expect(c.at, DateTime.utc(2026, 1, 5, 9, 7));
    expect(c.merchant, '自在軒 在地店');
  });

  test('digits the bank stars out are none', () {
    final c = read(told(card: '＊＊＊＊'));
    expect(c.amount, 75);
    expect(c.lastFour, isNull);
  });

  test('what is not told in those words is kept as written, not guessed', () {
    for (final text in [
      told(amount: r'US$12.99'),
      told(amount: r'NT$0元'),
      // More than an entry may be.
      told(amount: r'NT$99,999,999,999元'),
      told(when: '2026/02/30 10:00'),
      told(when: '2026/12/20 25:00'),
      told(when: '2026/12/20 16:60'),
      '【刷卡通知】您的刷卡已取消',
    ]) {
      final c = read(text);
      expect(c.text, text);
      expect((c.amount, c.merchant, c.lastFour), (0, '', null));
      expect(c.at, came);
      expect(c.sources, [const CaptureSource('n1', 'cathay')]);
    }
  });

  test('one from an app no reader knows is kept as written', () {
    final c = read(told(), from: 'com.example.bank');
    expect(c.text, told());
    expect(c.sources.single.from, 'com.example.bank');
  });

  test('a source is told by its reader', () {
    expect(sourceLabel('cathay'), '國泰世華通知');
    expect(sourceLabel('com.example.bank'), '通知');
  });

  test('each reader knows its own app and the mark of its notices', () {
    expect(
      NoticeReader.of('com.cathaybk.mymobibank.android'),
      NoticeReader.cathay,
    );
    expect(NoticeReader.of('com.example.bank'), isNull);
    expect(told(), startsWith(NoticeReader.cathay.mark));
    expect({
      for (final r in NoticeReader.values) r.app,
    }, hasLength(NoticeReader.values.length));
  });
}
