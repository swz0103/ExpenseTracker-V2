import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:core/time/utc_days.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:ledger_captures/ledger_captures.dart'
    show Mail, MailHeader, senderOf, textOfPage;

import '../../../core/diagnostics/app_fault.dart';
import '../../../core/diagnostics/error_log.dart';
import '../../../core/diagnostics/error_steps.dart';
import '../../../core/formatting/json_fields.dart';
import '../../../core/platform/bounded_https.dart';

/// Asks Gmail; `IoMailPort` on the phone, a fake in tests.
abstract interface class MailPort {
  /// Gmail's answer to a GET of [url] with [headers].
  Future<({int status, String body})> get(
    Uri url, {
    required Map<String, String> headers,
  });
}

/// Why reading the person's mail stopped.
enum MailProblem {
  /// The person closed Google's sign-in or did not allow access.
  notAllowed,

  /// Google did not answer, or the phone is offline.
  offline,

  /// The Google Cloud project the app is signed in through does not have
  /// the Gmail API turned on.
  notSetUp,

  /// Gmail refused or failed the request.
  refused,

  /// One mail came in a form it should not have, or is too large to come;
  /// the others may be read.
  unreadable,

  /// Gmail failed to give one mail: it may another time, and the others
  /// now.
  failed,

  /// One mail was deleted for good since it was found.
  gone,
}

/// A request to Gmail that failed: [detail] is what the app can say of it
/// for the error log, never shown and never Gmail's own sentence.
final class MailException implements AppFault {
  const MailException(this.problem, [this.detail]);

  final MailProblem problem;
  final String? detail;

  @override
  // Exception to error data: [detail] is what the app says of the
  // failure (see above), never Gmail's own sentence.
  String toString() =>
      'MailException(${problem.name}${detail == null ? '' : ', $detail'})';
}

/// The person's Gmail, read through its REST API with the
/// `gmail.readonly` scope: the mails a search finds, one by one. Nothing
/// is written, moved or marked read.
final class MailBox {
  MailBox(
    this._port, {
    required this._token,
    required this._forget,
    required this._revoke,
  });

  final MailPort _port;
  final Future<String?> Function({required bool interactive}) _token;
  final Future<void> Function(String token) _forget;

  /// Takes the leave a token stands for back from Google.
  final Future<void> Function(String token) _revoke;

  static final _messages = Uri.https(
    'gmail.googleapis.com',
    '/gmail/v1/users/me/messages',
  );

  /// How long Google's sign-in may take with its screens shown, as the
  /// person picks an account; and without them.
  static const signInWait = Duration(minutes: 2);
  static const quietSignInWait = Duration(seconds: 30);

  String? _cached;

  /// Asks for access, showing Google's screens when [interactive]. False
  /// when it was not given.
  Future<bool> signIn({bool interactive = true}) async =>
      await _access(interactive: interactive) != null;

  /// Lets go of the access: what the person allowed is taken back from
  /// Google, unless the leave is kept for something else the app does
  /// with it ([keepLeave]). Best effort, offline it only forgets here.
  Future<void> signOut({required bool keepLeave}) async {
    try {
      final token = keepLeave ? null : await _access(interactive: false);
      if (token != null) await _revoke(token);
    } on Object catch (error, stack) {
      // Taken back later in the Google account's settings, if wanted.
      ErrorLog.instance.record(ErrorSteps.driveRevoke, error, stack);
    }
    await _letGo();
  }

  /// Has Google forget the access held here.
  Future<void> _letGo() async {
    final token = _cached;
    _cached = null;
    if (token != null) await _forget(token);
  }

  /// The most mails one search finds: Gmail's own bound.
  static const most = 500;

  /// The ids of the mails [search] finds, as Gmail's own search box does,
  /// the latest first and [most] at most; those thrown away too, unless
  /// it says otherwise.
  Future<List<String>> find(String search) async {
    final found = _decoded(
      await _get(
        _messages.replace(
          queryParameters: {
            'q': search,
            'includeSpamTrash': 'true',
            'maxResults': '$most',
            'fields': 'messages(id)',
          },
        ),
      ),
      ofMail: false,
    );
    return [
      for (final m in found.objects('messages') ?? const <JsonFields>[])
        ?m.text('id'),
    ];
  }

  /// The mail [id], with its own words; or, given how the name of a [file]
  /// sent along ends, with that instead: asked for by itself unless it came
  /// within, and none where it has none. Read off the UI's thread, as it
  /// can be some MiB.
  Future<Mail> open(String id, {String? file}) async {
    final path = '${_messages.path}/${Uri.encodeComponent(id)}';
    final (mail, :apart) = await _apart(_mailIn, (
      id: id,
      file: file,
      body: await _get(
        _messages.replace(
          path: path,
          queryParameters: {
            'format': 'full',
            'fields': 'id,internalDate,payload',
          },
        ),
        ofMail: true,
      ),
    ));
    if (apart == null) return mail;
    return mail.withFile(
      await _apart(
        _fileIn,
        await _get(
          _messages.replace(
            path: '$path/attachments/${Uri.encodeComponent(apart)}',
            queryParameters: {'fields': 'data'},
          ),
          ofMail: true,
        ),
      ),
    );
  }

  /// [read] of [answer] on a thread of its own. Whatever it breaks on, the
  /// mail is one that cannot be read.
  static Future<R> _apart<A, R>(R Function(A answer) read, A answer) async {
    try {
      return await compute(read, answer);
    } on MailException {
      rethrow;
    } on Object catch (error) {
      throw MailException(MailProblem.unreadable, ErrorLog.describe(error));
    }
  }

  /// The mail Gmail's answer holds; `apart` is where its file is, when
  /// that is to be asked for by itself.
  static (Mail, {String? apart}) _mailIn(
    ({String id, String? file, String body}) answer,
  ) {
    final (:id, :file, :body) = answer;
    final json = _decoded(body, ofMail: true);
    final page = json.object('payload');
    final at = _cameAt(json);
    if (page == null) {
      throw const MailException(
        MailProblem.unreadable,
        'a mail without a body',
      );
    }
    final headers = _headersOf(page);
    final sender = senderOf(headers);
    final sent = file == null
        ? null
        : _partsOf(page, files: true)
              .where(
                (p) => (p.text('filename') ?? '').toLowerCase().endsWith(file),
              )
              .firstOrNull
              ?.object('body');
    final apart = sent?.text('attachmentId');
    return (
      Mail(
        id: id,
        from: sender.address,
        verified: sender.verified,
        at: dayOf(at).add(Duration(hours: at.hour, minutes: at.minute)),
        subject:
            headers
                .where((h) => h.name.toLowerCase() == 'subject')
                .firstOrNull
                ?.value ??
            '',
        text: file == null ? _wordsOf(page) : '',
        file: apart == null ? _bytesOf(sent) : const [],
      ),
      apart: apart,
    );
  }

  static Uint8List _fileIn(String body) =>
      _bytesOf(_decoded(body, ofMail: true));

  /// [payload] and every part within it, in the order they stand; of the
  /// [files] sent along none, nor what is in them, unless asked for.
  static List<JsonFields> _partsOf(JsonFields payload, {bool files = false}) {
    final parts = <JsonFields>[];
    final left = [payload];
    while (left.isNotEmpty) {
      final part = left.removeLast();
      if (!files && (part.text('filename') ?? '').isNotEmpty) continue;
      parts.add(part);
      left.addAll((part.objects('parts') ?? const <JsonFields>[]).reversed);
    }
    return parts;
  }

  /// When the mail [json] came. Gmail writes the milliseconds as words,
  /// read here as the JSON number they are.
  static DateTime _cameAt(JsonFields json) {
    try {
      return DateTime.fromMillisecondsSinceEpoch(
        JsonFields({'at': jsonDecode(json.need('internalDate'))}).need('at'),
      );
    } on FormatException catch (error) {
      // Its words can quote the mail: the type alone.
      throw MailException(MailProblem.unreadable, ErrorLog.describe(error));
    }
  }

  /// The headers of a mail's [payload] as they stand over it, the topmost
  /// first.
  static List<MailHeader> _headersOf(JsonFields payload) => [
    for (final h in payload.objects('headers') ?? const <JsonFields>[])
      (name: h.text('name') ?? '', value: h.text('value') ?? ''),
  ];

  /// What the mail says: its plain words, or, where its sender gave none,
  /// those of its page.
  static String _wordsOf(JsonFields payload) {
    final parts = _partsOf(payload);
    String? of(String type) => parts
        .where((p) => p.text('mimeType')?.toLowerCase() == type)
        .map((p) => _body(p.object('body')))
        .where((words) => words.trim().isNotEmpty)
        .firstOrNull;
    return of('text/plain')?.trim() ?? textOfPage(of('text/html') ?? '');
  }

  /// The words in the [body] of a part. Gmail hands a mail's own over in
  /// UTF-8 whatever the sender wrote them in.
  static String _body(JsonFields? body) =>
      utf8.decode(_bytesOf(body), allowMalformed: true);

  static Uint8List _bytesOf(JsonFields? body) {
    try {
      return base64Url.decode(base64Url.normalize(body?.text('data') ?? ''));
    } on FormatException catch (error) {
      // Its words can quote the body: the type alone.
      throw MailException(MailProblem.unreadable, ErrorLog.describe(error));
    }
  }

  Future<String?> _access({required bool interactive}) async =>
      _cached ??= await _token(interactive: interactive).timeout(
        interactive ? signInWait : quietSignInWait,
        onTimeout: () => throw const MailException(MailProblem.offline),
      );

  /// Gmail's answer to [url]; asked once more with fresh access when
  /// Google says the one held ran out. Never shows Google's screens. What
  /// is wrong with the one mail asked for ([ofMail]) is told apart from
  /// what stops them all.
  Future<String> _get(Uri url, {bool ofMail = false}) async {
    for (var attempt = 0; ; attempt++) {
      final token = await _access(interactive: false);
      if (token == null) throw const MailException(MailProblem.notAllowed);
      final ({int status, String body}) answer;
      try {
        answer = await _port.get(
          url,
          headers: {'authorization': 'Bearer $token'},
        );
      } on AnswerTooLarge catch (error) {
        // Exception to error data: what went wrong, by its type alone.
        throw MailException(
          ofMail ? MailProblem.unreadable : MailProblem.refused,
          ErrorLog.describe(error),
        );
      } on RedirectRefused catch (error) {
        throw MailException(MailProblem.refused, ErrorLog.describe(error));
      } on IOException catch (error) {
        throw MailException(MailProblem.offline, ErrorLog.describe(error));
      } on TimeoutException catch (error) {
        throw MailException(MailProblem.offline, ErrorLog.describe(error));
      } on FormatException catch (error) {
        throw _garbled(error, ofMail: ofMail);
      }
      if (answer.status == 401 && attempt == 0) {
        await _letGo();
        continue;
      }
      if (answer.status != 200) {
        _refuse(answer.status, answer.body, ofMail: ofMail);
      }
      return answer.body;
    }
  }

  static JsonFields _decoded(String body, {required bool ofMail}) {
    try {
      return JsonFields.decode(body);
    } on FormatException catch (error) {
      throw _garbled(error, ofMail: ofMail);
    }
  }

  /// An answer that is not one of Gmail's: told by the type of [error]
  /// alone, as its words can quote the body.
  static MailException _garbled(
    FormatException error, {
    required bool ofMail,
    // Exception to error data: what went wrong, by its type alone.
  }) => MailException(
    ofMail ? MailProblem.failed : MailProblem.refused,
    ErrorLog.describe(error),
  );

  /// Refuses a request Gmail answered with [status] and [body]: told as
  /// the status and the code of Google's reason, never its sentence.
  static Never _refuse(int status, String body, {required bool ofMail}) {
    final problem = switch (status) {
      HttpStatus.notFound || HttpStatus.gone when ofMail => MailProblem.gone,
      HttpStatus.badRequest || >= 500 when ofMail => MailProblem.failed,
      _ => MailProblem.refused,
    };
    final String reason;
    try {
      final errors = JsonFields.decode(body).object('error')?.objects('errors');
      reason = errors?.firstOrNull?.text('reason') ?? '';
    } on FormatException {
      // Exception to error data: a body that is not JSON has no reason;
      // the status is a number of Gmail's.
      throw MailException(problem, 'HTTP $status');
    }
    // Exception to error data: the status, and a reason held to [_code],
    // one word of Google's own.
    throw MailException(
      reason == _notTurnedOn ? MailProblem.notSetUp : problem,
      'HTTP $status ${_code.hasMatch(reason) ? reason : ''}'.trim(),
    );
  }

  /// Google's code for an API its project does not have turned on.
  static const _notTurnedOn = 'accessNotConfigured';

  /// A reason's code as Google writes it: one word of letters.
  static final _code = RegExp(r'^[A-Za-z]{1,64}$');
}
