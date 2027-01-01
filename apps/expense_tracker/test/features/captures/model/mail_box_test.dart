import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:expense_tracker/src/core/platform/bounded_https.dart';
import 'package:expense_tracker/src/features/captures/model/mail_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/ledger_captures.dart' show Mail;

typedef _Answer = ({int status, String body});

/// Gmail in memory: each GET kept, and answered with the next of
/// [answers], or thrown.
final class _Gmail implements MailPort {
  _Gmail(this.answers);

  final List<Object> answers;
  final asked = <Uri>[];
  final tokens = <String?>[];

  @override
  Future<_Answer> get(Uri url, {required Map<String, String> headers}) async {
    asked.add(url);
    tokens.add(headers['authorization']);
    return switch (answers.removeAt(0)) {
      final _Answer answer => answer,
      final Object error => throw error as Exception,
    };
  }
}

void main() {
  /// Whether Google's screens were allowed, at each ask for access.
  final screens = <bool>[];
  final forgotten = <String>[];
  final revoked = <String>[];
  setUp(() {
    screens.clear();
    forgotten.clear();
    revoked.clear();
  });

  MailBox over(_Gmail gmail, {String? Function(int ask)? token}) => MailBox(
    gmail,
    token: ({required interactive}) async {
      screens.add(interactive);
      return token == null ? 't${screens.length}' : token(screens.length);
    },
    forget: (token) async => forgotten.add(token),
    revoke: (token) async => revoked.add(token),
  );

  _Answer ok(Object? json) => (status: 200, body: jsonEncode(json));
  _Answer refused(int status, [Object? json]) =>
      (status: status, body: json == null ? '' : jsonEncode(json));

  String data(String words) =>
      base64Url.encode(utf8.encode(words)).replaceAll('=', '');
  Map<String, Object?> part(String type, String words) => {
    'mimeType': type,
    'body': {'data': data(words)},
  };

  Matcher fails(MailProblem problem, [Object? detail]) => throwsA(
    isA<MailException>()
        .having((e) => e.problem, 'problem', problem)
        .having((e) => e.detail, 'detail', detail ?? anything),
  );

  test('a search is asked for as it is, and gives the ids it found', () async {
    final gmail = _Gmail([
      ok({
        'messages': [
          {'id': 'b'},
          {'threadId': 'x'},
          {'id': 'a'},
        ],
      }),
      ok(const <String, Object?>{}),
    ]);
    final box = over(gmail);
    expect(await box.find('from:(a@b.example) 刷卡'), ['b', 'a']);
    final url = gmail.asked.single;
    expect((url.scheme, url.host), ('https', 'gmail.googleapis.com'));
    expect(url.path, '/gmail/v1/users/me/messages');
    expect(url.queryParameters, {
      'q': 'from:(a@b.example) 刷卡',
      'includeSpamTrash': 'true',
      'maxResults': '500',
      'fields': 'messages(id)',
    });
    expect(await box.find('none'), isEmpty);
    expect(gmail.tokens, ['Bearer t1', 'Bearer t1']);
    expect(screens, [false], reason: "Google's screens are never shown");
  });

  group('a mail', () {
    final at = DateTime(2026, 12, 20, 10, 24, 40);

    Future<Mail> open(Map<String, Object?> payload) async {
      final gmail = _Gmail([
        ok({
          'id': 'm/1',
          'internalDate': '${at.millisecondsSinceEpoch}',
          'payload': payload,
        }),
      ]);
      final mail = await over(gmail).open('m/1');
      expect(gmail.asked.single.path, endsWith('/messages/m%2F1'));
      expect(gmail.asked.single.queryParameters['format'], 'full');
      return mail;
    }

    test('its sender, subject and minute, and its plain words', () async {
      final mail = await open({
        'mimeType': 'multipart/alternative',
        'headers': [
          {'name': 'FROM', 'value': '某銀行 <Card@Bank.example>'},
          {'name': 'Subject', 'value': '消費通知'},
          {'name': 'Subject', 'value': '第二個'},
        ],
        'parts': [
          part('text/html', '<p>網頁</p>'),
          part('text/plain', ' 金額 75 元\n'),
        ],
      });
      expect(mail.id, 'm/1');
      expect((mail.from, mail.verified), ('card@bank.example', false));
      expect(mail.subject, '消費通知');
      // The clock on the wall, in UTC as every day of the book is.
      expect(mail.at, DateTime.utc(2026, 12, 20, 10, 24));
      expect(mail.text, '金額 75 元');
    });

    test("is its sender's own when Gmail says so over it", () async {
      for (final (results, verified) in [
        (['mx.google.com; dmarc=pass header.from=bank.example'], true),
        (
          [
            'mx.google.com; dmarc=fail header.from=bank.example',
            'mx.google.com; dmarc=pass header.from=bank.example',
          ],
          false,
        ),
      ]) {
        final mail = await open({
          'mimeType': 'text/plain',
          'headers': [
            for (final result in results)
              {'name': 'Authentication-Results', 'value': result},
            {'name': 'From', 'value': '某銀行 <card@bank.example>'},
          ],
        });
        expect(mail.verified, verified, reason: '$results');
      }
    });

    test('the words of its page where it has no plain ones', () async {
      final mail = await open({
        'mimeType': 'multipart/mixed',
        'parts': [
          {
            'mimeType': 'multipart/related',
            'parts': [
              part('text/plain', ' \n'),
              part('TEXT/HTML', '<tr><td>金額</td><td>75</td></tr>'),
            ],
          },
        ],
      });
      expect(mail.text, '金額\t75');
      expect((mail.from, mail.subject), ('', ''));
    });

    test('a file sent along is not its words', () async {
      final mail = await open({
        'mimeType': 'multipart/mixed',
        'filename': '',
        'parts': [
          {...part('text/plain', '附件'), 'filename': 'a.txt'},
          part('text/html', '內文'),
        ],
      });
      expect(mail.text, '內文');
    });

    test(
      'the file sent along is asked for by itself, and read whole',
      () async {
        Map<String, Object?> file(String name, Map<String, Object?> body) => {
          'mimeType': 'application/octet-stream',
          'filename': name,
          'body': body,
        };
        Map<String, Object?> mailWith(List<Object?> parts) => {
          'internalDate': '${at.millisecondsSinceEpoch}',
          'payload': {
            'mimeType': 'multipart/mixed',
            'parts': [part('text/html', '內文'), ...parts],
          },
        };
        const rows = '\u{FEFF}表頭=M|\r\nM|手機條碼|\r\n';
        final gmail = _Gmail([
          ok(
            mailWith([
              file('說明.pdf', {'attachmentId': 'x'}),
              {
                'mimeType': 'multipart/mixed',
                'parts': [
                  file('A1.CSV', {'attachmentId': 'f/1', 'size': 5}),
                ],
              },
            ]),
          ),
          ok({'size': 5, 'data': data(rows)}),
        ]);
        final mail = await over(gmail).open('m/1', file: '.csv');
        expect(mail.file, utf8.encode(rows));
        expect(mail.text, '');
        final url = gmail.asked.last;
        expect(url.path, endsWith('/messages/m%2F1/attachments/f%2F1'));
        expect(url.queryParameters, {'fields': 'data'});
        expect(gmail.tokens, ['Bearer t1', 'Bearer t1']);
        // One small enough came with the mail; one of another kind is not
        // it.
        for (final (parts, words) in [
          (
            [
              file('a.csv', {'data': data('M|a')}),
            ],
            'M|a',
          ),
          (
            [
              file('說明.pdf', {'attachmentId': 'x'}),
            ],
            '',
          ),
        ]) {
          final box = over(_Gmail([ok(mailWith(parts))]));
          final file = (await box.open('m', file: '.csv')).file;
          expect(utf8.decode(file), words);
        }
      },
    );

    test('one with no words at all is empty', () async {
      expect((await open({'mimeType': 'image/png'})).text, '');
    });

    test('one that cannot be read is told apart, its words not told', () async {
      for (final json in [
        {'internalDate': '5'},
        {'payload': part('text/plain', 'a')},
        {'internalDate': 'x', 'payload': part('text/plain', 'a')},
      ]) {
        await expectLater(
          over(_Gmail([ok(json)])).open('m'),
          fails(MailProblem.unreadable),
        );
      }
      await expectLater(
        over(
          _Gmail([
            ok({
              'internalDate': '5',
              'payload': {
                'mimeType': 'text/plain',
                'body': {'data': '密碼!'},
              },
            }),
          ]),
        ).open('m'),
        fails(MailProblem.unreadable, isNot(contains('密碼'))),
      );
    });
  });

  group('one mail that does not come', () {
    final url = Uri.parse('https://gmail.googleapis.com/x');

    test('is told apart from what stops them all', () async {
      for (final (answer, problem) in <(Object, MailProblem)>[
        (AnswerTooLarge(5, url), MailProblem.unreadable),
        (refused(500), MailProblem.failed),
        (refused(503), MailProblem.failed),
        (refused(400), MailProblem.failed),
        ((status: 200, body: '<html>'), MailProblem.failed),
        ((status: 200, body: '[]'), MailProblem.failed),
        (const FormatException('bytes'), MailProblem.failed),
        (refused(404), MailProblem.gone),
        (refused(410), MailProblem.gone),
        (refused(403), MailProblem.refused),
        (refused(429), MailProblem.refused),
        (RedirectRefused(url), MailProblem.refused),
        (const SocketException('x'), MailProblem.offline),
        (TimeoutException('x'), MailProblem.offline),
      ]) {
        await expectLater(
          over(_Gmail([answer])).open('m'),
          fails(problem),
          reason: '$answer',
        );
      }
    });

    test('nor does its file', () async {
      for (final (answer, problem) in <(Object, MailProblem)>[
        (AnswerTooLarge(5, url), MailProblem.unreadable),
        (refused(500), MailProblem.failed),
        (refused(404), MailProblem.gone),
      ]) {
        final mail = ok({
          'internalDate': '1000',
          'payload': {
            'mimeType': 'application/pdf',
            'filename': 'a.pdf',
            'body': {'attachmentId': 'f'},
          },
        });
        await expectLater(
          over(_Gmail([mail, answer])).open('m', file: '.pdf'),
          fails(problem),
          reason: '$answer',
        );
      }
    });
  });

  group('access', () {
    test('asked for with Google\'s screens, and held', () async {
      final gmail = _Gmail([ok(const <String, Object?>{})]);
      final box = over(gmail);
      expect(await box.signIn(), isTrue);
      expect(screens, [true]);
      await box.find('a');
      expect(screens, [true]);
      expect(gmail.tokens, ['Bearer t1']);
    });

    test('not given: nothing is asked of Gmail', () async {
      final gmail = _Gmail([]);
      final box = over(gmail, token: (_) => null);
      expect(await box.signIn(interactive: false), isFalse);
      await expectLater(box.find('a'), fails(MailProblem.notAllowed));
      expect(screens, [false, false]);
      expect(gmail.asked, isEmpty);
    });

    test('run out: taken anew once, the old one forgotten', () async {
      final gmail = _Gmail([
        refused(401),
        ok({
          'messages': [
            {'id': 'a'},
          ],
        }),
        refused(401),
        refused(401),
      ]);
      final box = over(gmail);
      expect(await box.find('a'), ['a']);
      expect(gmail.tokens, ['Bearer t1', 'Bearer t2']);
      expect(forgotten, ['t1']);
      await expectLater(box.find('a'), fails(MailProblem.refused, 'HTTP 401'));
      expect(forgotten, ['t1', 't2']);
    });

    test('taken back from Google, or only forgotten where it is used for '
        'something else', () async {
      final box = over(_Gmail([ok(const <String, Object?>{})]));
      await box.signIn();
      await box.signOut(keepLeave: true);
      await box.signOut(keepLeave: true);
      expect(revoked, isEmpty);
      expect(forgotten, ['t1']);
      await box.signOut(keepLeave: false);
      expect(revoked, ['t2']);
      expect(forgotten, ['t1', 't2']);
      await box.find('a');
      expect(screens, [true, false, false], reason: 'asked anew, unseen');
    });

    test('none held, or the phone offline: nothing to take back', () async {
      await over(_Gmail([]), token: (_) => null).signOut(keepLeave: false);
      expect([...revoked, ...forgotten], isEmpty);
      final box = MailBox(
        _Gmail([]),
        token: ({required interactive}) async => 't',
        forget: (token) async => forgotten.add(token),
        revoke: (_) async => throw const SocketException('offline'),
      );
      await box.signOut(keepLeave: false);
      expect(forgotten, ['t']);
    });

    testWidgets('a sign-in that never answers is given up on', (tester) async {
      final box = MailBox(
        _Gmail([]),
        token: ({required interactive}) => Completer<String?>().future,
        forget: (_) async {},
        revoke: (_) async {},
      );
      for (final (interactive, wait) in [
        (true, MailBox.signInWait),
        (false, MailBox.quietSignInWait),
      ]) {
        Object? problem;
        box
            .signIn(interactive: interactive)
            .then(
              (_) {},
              onError: (Object e) {
                problem = e;
              },
            )
            .ignore();
        await tester.pump(wait - const Duration(seconds: 1));
        expect(problem, isNull);
        await tester.pump(const Duration(seconds: 1));
        expect('$problem', 'MailException(offline)');
      }
    });
  });

  group('a request that fails', () {
    Future<Object> problemOf(Object answer) async {
      try {
        await over(_Gmail([answer])).find('a');
      } on MailException catch (error) {
        return (error.problem, error.detail);
      }
      return 'none';
    }

    test('no connection, or none in time', () async {
      expect(
        await problemOf(const SocketException('Failed host lookup: gmail')),
        (MailProblem.offline, 'SocketException'),
      );
      expect(await problemOf(TimeoutException('x')), (
        MailProblem.offline,
        'TimeoutException',
      ));
    });

    test('an answer too large, or sent elsewhere', () async {
      final url = Uri.parse('https://gmail.googleapis.com/x');
      for (final error in [
        AnswerTooLarge(5, url),
        RedirectRefused(url),
        const FormatException('bytes'),
      ]) {
        expect(await problemOf(error), (
          MailProblem.refused,
          '${error.runtimeType}',
        ));
      }
    });

    test('the Gmail API not turned on is told apart', () async {
      Map<String, Object?> error(String reason) => {
        'error': {
          'message': 'Gmail API has not been used in project 5',
          'errors': [
            {'reason': reason},
          ],
        },
      };
      expect(await problemOf(refused(403, error('accessNotConfigured'))), (
        MailProblem.notSetUp,
        'HTTP 403 accessNotConfigured',
      ));
      expect(await problemOf(refused(403, error('insufficientPermissions'))), (
        MailProblem.refused,
        'HTTP 403 insufficientPermissions',
      ));
      // Never a sentence, whatever stands where the code should.
      expect(await problemOf(refused(403, error('me@example.com said'))), (
        MailProblem.refused,
        'HTTP 403',
      ));
    });

    test('an answer that is no JSON, or not Gmail\'s', () async {
      expect(await problemOf((status: 200, body: '<html>')), (
        MailProblem.refused,
        'FormatException',
      ));
      for (final body in ['', '<html>', '{}', '{"error":{"errors":[]}}']) {
        expect(await problemOf((status: 500, body: body)), (
          MailProblem.refused,
          'HTTP 500',
        ));
      }
    });
  });
}
