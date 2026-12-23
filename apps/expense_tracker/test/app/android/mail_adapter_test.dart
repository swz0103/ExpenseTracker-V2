import 'dart:io';

import 'package:expense_tracker/src/app/android/mail_adapter.dart';
import 'package:expense_tracker/src/core/platform/bounded_https.dart';
import 'package:flutter_test/flutter_test.dart';

/// Every connection goes to [_server], as if it were Gmail's.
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
      Uri.parse(
        'http://${_server.address.host}:${_server.port}${url.path}?${url.query}',
      ),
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
  final url = Uri.parse('https://gmail.googleapis.com/gmail/v1/x?q=a');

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

  Future<({int status, String body})> ask() =>
      IoMailPort(client: () => _ToServer(server, opened))
          .get(url, headers: {'authorization': 'Bearer t'});

  test('a GET with the access given, and the answer as it is', () async {
    answer = (response) => response
      ..statusCode = 403
      ..headers.contentType = ContentType.json
      ..write('{"error":"元"}');
    expect(await ask(), (status: 403, body: '{"error":"元"}'));
    expect(opened, [url]);
    final request = asked.single;
    expect((request.method, request.uri.query), ('GET', 'q=a'));
    expect(request.headers.value('authorization'), 'Bearer t');
  });

  test('sent elsewhere, it is not followed', () async {
    answer = (response) => response
      ..statusCode = 302
      ..headers.set('location', 'https://example.com/x');
    await expectLater(ask(), throwsA(isA<RedirectRefused>()));
    expect(opened, hasLength(1));
  });

  test('an answer far too long is not read', () async {
    answer = (response) =>
        response.write('x' * (IoMailPort.maxAnswerBytes + 1));
    await expectLater(ask(), throwsA(isA<AnswerTooLarge>()));
  });
}
