import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/ledger_captures.dart';

void main() {
  test('the way in says how many wait, and nothing of none', () {
    expect(CaptureWords.open(0), '通知匣');
    expect(CaptureWords.open(3), '通知匣，3 筆待處理');
  });

  test('the button books what is ticked, and is only named with none', () {
    expect(CaptureWords.book(2, '343'), '入帳 2 筆 · 343');
    expect(CaptureWords.book(0, '0'), '入帳');
    expect(CaptureWords.spokenBook(2, '343 元'), '入帳 2 筆，343 元');
    expect(CaptureWords.spokenBook(0, '0 元'), '入帳');
  });

  test('what was done is told in the past, with how many', () {
    expect(CaptureWords.didBook(2), '已入帳 2 筆');
    expect(CaptureWords.didSkip(1), '已略過 1 筆');
    expect(CaptureWords.didBookSelf(3), '刷卡自動入帳 3 筆');
    expect(CaptureWords.didCard('5678', '日常卡'), '以後末四碼 5678 就記在「日常卡」');
  });

  test('a trade in shares is told whole in words, for a version that knows '
      'of none', () {
    expect(
      CaptureWords.tradeText('台灣範例', 1000, 50050, sell: false),
      '買進 台灣範例 1,000 股 · 50,050 元',
    );
    expect(
      CaptureWords.tradeText('台灣範例', 30, 1203, sell: true),
      '賣出 台灣範例 30 股 · 1,203 元',
    );
  });

  test('facts on a line, and as a screen reader says them', () {
    expect(CaptureWords.line(['今天', '餐飲']), '今天 · 餐飲');
    expect(CaptureWords.spokenLine(['今天', '餐飲']), '今天，餐飲');
  });

  test('the shape a bank writes in begins with its mark', () {
    expect(NoticeWords.cathay, startsWith('^${NoticeWords.cathayMark}'));
  });
}
