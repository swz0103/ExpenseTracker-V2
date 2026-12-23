import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:core/time/utc_days.dart';
import 'package:ledger_captures/ledger_captures.dart'
    show Mail, mailAddress, textOfPage;

import '../../../core/diagnostics/app_fault.dart';
import '../../../core/diagnostics/error_log.dart';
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
  MailBox(this._port, {required this._token, required this._forget});

  final MailPort _port;
  final Future<String?> Function({required bool interactive}) _token;
  final Future<void> Function(String token) _forget;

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

  /// Has Google forget the access held here; what the person allowed
  /// stays allowed.
  Future<void> letGo() async {
    final token = _cached;
    _cached = null;
    if (token != null) await _forget(token);
  }

  /// The ids of the mails [search] finds, as Gmail's own search box does,
  /// the latest first and [most] at most.
  Future<List<String>> find(String search, {required int most}) async {
    final found = await _get(
      _messages.replace(
        queryParameters: {
          'q': search,
          'maxResults': '$most',
          'fields': 'messages(id)',
        },
      ),
    );
    return [
      for (final m in found.objects('messages') ?? const <JsonFields>[])
        ?m.text('id'),
    ];
  }

  /// The mail [id].
  Future<Mail> open(String id) async {
    final json = await _get(
      _messages.replace(
        path: '${_messages.path}/${Uri.encodeComponent(id)}',
        queryParameters: {
          'format': 'full',
          'fields': 'id,internalDate,payload',
        },
      ),
    );
    final page = json.object('payload');
    final at = _cameAt(json);
    if (page == null) {
      throw const MailException(MailProblem.refused, 'a mail without a body');
    }
    return Mail(
      id: id,
      from: mailAddress(_header(page, 'from')),
      at: dayOf(at).add(Duration(hours: at.hour, minutes: at.minute)),
      subject: _header(page, 'subject'),
      text: _wordsOf(page),
    );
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
      throw MailException(MailProblem.refused, ErrorLog.describe(error));
    }
  }

  static String _header(JsonFields part, String name) =>
      [
        for (final h in part.objects('headers') ?? const <JsonFields>[])
          if (h.text('name')?.toLowerCase() == name) h.text('value') ?? '',
      ].firstOrNull ??
      '';

  /// What the mail says: its plain words, or, where its sender gave none,
  /// those of its page.
  static String _wordsOf(JsonFields payload) {
    final parts = _partsOf(payload).toList();
    String? of(String type) => parts
        .where((p) => p.text('mimeType')?.toLowerCase() == type)
        .map(_body)
        .where((words) => words.trim().isNotEmpty)
        .firstOrNull;
    return of('text/plain')?.trim() ?? textOfPage(of('text/html') ?? '');
  }

  /// [part] and every part within it, but for files sent along.
  static Iterable<JsonFields> _partsOf(JsonFields part) sync* {
    if ((part.text('filename') ?? '').isNotEmpty) return;
    yield part;
    for (final inner in part.objects('parts') ?? const <JsonFields>[]) {
      yield* _partsOf(inner);
    }
  }

  /// The words of one [part]. Gmail hands them over in UTF-8 whatever the
  /// sender wrote them in.
  static String _body(JsonFields part) {
    final data = part.object('body')?.text('data') ?? '';
    try {
      return utf8.decode(
        base64Url.decode(base64Url.normalize(data)),
        allowMalformed: true,
      );
    } on FormatException catch (error) {
      // Its words can quote the body: the type alone.
      throw MailException(MailProblem.refused, ErrorLog.describe(error));
    }
  }

  Future<String?> _access({required bool interactive}) async =>
      _cached ??= await _token(interactive: interactive).timeout(
        interactive ? signInWait : quietSignInWait,
        onTimeout: () => throw const MailException(MailProblem.offline),
      );

  /// Gmail's answer to [url]; asked once more with fresh access when
  /// Google says the one held ran out. Never shows Google's screens.
  Future<JsonFields> _get(Uri url) async {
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
        throw MailException(MailProblem.refused, ErrorLog.describe(error));
      } on RedirectRefused catch (error) {
        throw MailException(MailProblem.refused, ErrorLog.describe(error));
      } on IOException catch (error) {
        throw MailException(MailProblem.offline, ErrorLog.describe(error));
      } on TimeoutException catch (error) {
        throw MailException(MailProblem.offline, ErrorLog.describe(error));
      }
      if (answer.status == 401 && attempt == 0) {
        await letGo();
        continue;
      }
      if (answer.status != 200) _refuse(answer.status, answer.body);
      try {
        return JsonFields.decode(answer.body);
      } on FormatException catch (error) {
        // Its words can quote the body: the type alone.
        throw MailException(MailProblem.refused, ErrorLog.describe(error));
      }
    }
  }

  /// Refuses a request Gmail answered with [status] and [body]: told as
  /// the status and the code of Google's reason, never its sentence.
  static Never _refuse(int status, String body) {
    final String reason;
    try {
      final errors = JsonFields.decode(body).object('error')?.objects('errors');
      reason = errors?.firstOrNull?.text('reason') ?? '';
    } on FormatException {
      // A body that is not JSON has no reason.
      throw MailException(MailProblem.refused, 'HTTP $status');
    }
    throw MailException(
      reason == _notTurnedOn ? MailProblem.notSetUp : MailProblem.refused,
      'HTTP $status ${_code.hasMatch(reason) ? reason : ''}'.trim(),
    );
  }

  /// Google's code for an API its project does not have turned on.
  static const _notTurnedOn = 'accessNotConfigured';

  /// A reason's code as Google writes it: one word of letters.
  static final _code = RegExp(r'^[A-Za-z]{1,64}$');
}
