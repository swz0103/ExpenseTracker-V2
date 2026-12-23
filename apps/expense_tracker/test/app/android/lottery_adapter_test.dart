import 'dart:io';

import 'package:expense_tracker/src/app/android/lottery_adapter.dart';
import 'package:expense_tracker/src/core/platform/bounded_https.dart';
import 'package:flutter_test/flutter_test.dart';

/// Every connection goes to [_server], as if it were the ministry's.
final class _ToServer implements HttpClient {
  _ToServer(this._server, this.opened);

  final HttpServer _server;
  final List<Uri> opened;
  final _client = HttpClient();

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) {
    opened.add(url);
    return _client.openUrl(
      method,
      Uri.parse('http://${_server.address.host}:${_server.port}${url.path}'),
    );
  }

  @override
  void close({bool force = false}) => _client.close(force: force);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late HttpServer server;
  late List<Uri> opened;
  final asked = <HttpRequest>[];
  late void Function(HttpResponse response) answer;

  setUp(() async {
    asked.clear();
    opened = [];
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      asked.add(request);
      answer(request.response);
      await request.response.close();
    });
  });
  tearDown(() => server.close(force: true));

  MinistryLotteryPort port() =>
      MinistryLotteryPort(client: () => _ToServer(server, opened));

  test("the ministry's file, asked for with nothing of the book", () async {
    answer = (response) => response
      ..headers.contentType = ContentType('text', 'xml', charset: 'utf-8')
      ..write('<rss>特別獎</rss>');
    expect(await port().feed(), '<rss>特別獎</rss>');
    expect(opened, [Uri.parse('https://invoice.etax.nat.gov.tw/invoice.xml')]);
    final request = asked.single;
    expect((request.method, request.uri.query), ('GET', ''));
    expect(request.contentLength, lessThanOrEqualTo(0));
    expect(request.cookies, isEmpty);
  });

  test('another answer is refused by its number', () async {
    answer = (response) => response.statusCode = 503;
    await expectLater(port().feed(), throwsA(isA<HttpRefused>()));
  });

  test('sent elsewhere, it is not followed', () async {
    answer = (response) => response
      ..statusCode = 302
      ..headers.set('location', 'https://example.com/invoice.xml');
    await expectLater(port().feed(), throwsA(isA<RedirectRefused>()));
    expect(opened, hasLength(1));
  });

  test('a file far too long is not read', () async {
    answer = (response) =>
        response.write('x' * (MinistryLotteryPort.maxFeedBytes + 1));
    await expectLater(port().feed(), throwsA(isA<AnswerTooLarge>()));
  });
}
