import 'dart:async';
import 'dart:convert';

import 'package:market/market_data.dart';
import 'package:test/test.dart';

/// TWSE's year report (個股月成交資訊, FMSRFK) in the shape it answered
/// with on 2026-12-01 for 2330 in 112 (2023): one request, twelve months.
Map<String, Object?> _year(int roc, int months) => {
  'stat': 'OK',
  'date': '${roc + 1911}0101',
  'title': '$roc年2330 台積電           月成交資訊',
  'fields': [
    '年度',
    '月份',
    '最高價',
    '最低價',
    '加權(A/B)平均價',
    '成交筆數',
    '成交金額(A)',
    '成交股數(B)',
    '週轉率(%)',
  ],
  'data': [
    for (var m = 1; m <= months; m++)
      [
        roc,
        m,
        '543.00',
        '443.00',
        '${500 + m}.89',
        '620,224',
        '295,818,406,287',
        '587,061,398',
        '2.26',
      ],
  ],
};

final class _Twse implements MarketTransport {
  final asked = <Uri>[];
  Object? Function(Uri uri) answer = (_) => _year(112, 12);

  @override
  Future<MarketResponse> get(Uri uri) async {
    asked.add(uri);
    return MarketResponse(200, jsonEncode(answer(uri)));
  }
}

/// A request that never got an answer.
final class SocketLikeFailure implements Exception {
  const SocketLikeFailure();
}

void main() {
  test('a year report reads each month\'s weighted average price', () {
    final figures = yearReportFigures(_year(112, 12));
    expect(figures, hasLength(12));
    expect(figures.first, const MonthFigure(2023, 1, '501.89'));
    expect(figures.last, const MonthFigure(2023, 12, '512.89'));
  });

  test('TWSE\'s "no data" is an empty year; a busy reply is no year', () {
    expect(yearReportFigures({'stat': '很抱歉，沒有符合條件的資料!'}), isEmpty);
    for (final stat in ['很抱歉，目前線上人數過多，請您稍候再試', '']) {
      expect(() => yearReportFigures({'stat': stat}), throwsFormatException);
    }
    expect(
      () => yearReportFigures({
        'stat': 'OK',
        'fields': ['年度', '月份'],
        'data': <Object?>[],
      }),
      throwsFormatException,
    );
  });

  test('a row that is not as wide as its headings is no figure', () {
    final short = _year(112, 1);
    ((short['data']! as List).single as List).removeLast();
    expect(() => yearReportFigures(short), throwsFormatException);
    final long = _year(112, 1);
    ((long['data']! as List).single as List<Object?>).add('1');
    expect(() => yearReportFigures(long), throwsFormatException);
  });

  test('one request a year, on the month reports\' host and pacing; this '
      'month is left out as unfinished', () async {
    final twse = _Twse()..answer = (_) => _year(115, 12);
    final gaps = <Duration>[];
    final gateway = MarketDataGateway(
      transport: twse,
      clock: () => DateTime.utc(2026, 12, 1, 4),
      pause: (gap) async => gaps.add(gap),
    );
    final year = await gateway.yearFigures('2330', 2026);
    expect(year.state, MarketState.available);
    // December is this month: not finished.
    expect(year.value, hasLength(11));
    await gateway.yearFigures('2330', 2025);
    expect(twse.asked, hasLength(2));
    expect(twse.asked.first, MarketDataGateway.twseYearUri('2330', 2026));
    expect(twse.asked.first.host, MarketDataGateway.twseHistoryHost);
    expect(twse.asked.first.queryParameters['date'], '20260101');
    expect(gaps, everyElement(MarketDataGateway.defaultMonthReportGap));
  });

  test('a busy reply fails and is asked again, not kept', () async {
    final twse = _Twse()..answer = (_) => {'stat': '很抱歉，目前線上人數過多，請您稍候再試'};
    final gateway = MarketDataGateway(
      transport: twse,
      monthReportGap: Duration.zero,
      retryAfter: Duration.zero,
      clock: () => DateTime.utc(2026, 12, 1, 4),
    );
    expect((await gateway.yearFigures('2330', 2023)).state, MarketState.failed);
    twse.answer = (_) => _year(112, 12);
    expect((await gateway.yearFigures('2330', 2023)).value, hasLength(12));
  });

  test('a copy kept from before, standing in for a failed request, is '
      'stale, so its missing months are not taken for no trade', () async {
    final twse = _Twse()..answer = (_) => _year(112, 10);
    var now = DateTime.utc(2026, 12, 1, 4);
    final gateway = MarketDataGateway(
      transport: twse,
      monthReportGap: Duration.zero,
      retryAfter: Duration.zero,
      clock: () => now,
    );
    expect(
      (await gateway.yearFigures('2330', 2023)).state,
      MarketState.available,
    );
    now = now.add(const Duration(days: 40));
    twse.answer = (_) => throw const SocketLikeFailure();
    final later = await gateway.yearFigures('2330', 2023);
    expect(later.state, MarketState.stale);
    expect(later.value, hasLength(10));
  });

  test('a hung year report fails at its deadline', () async {
    final gateway = MarketDataGateway(
      transport: _Hung(),
      monthReportGap: Duration.zero,
      requestDeadline: const Duration(milliseconds: 50),
    );
    expect((await gateway.yearFigures('2330', 2023)).state, MarketState.failed);
  });
}

final class _Hung implements MarketTransport {
  @override
  Future<MarketResponse> get(Uri uri) => Completer<MarketResponse>().future;
}
