import 'dart:io';

import 'package:expense_tracker/src/app/android/market_cache_adapter.dart';
import 'package:expense_tracker/src/core/platform/bounded_https.dart';
import 'package:expense_tracker/src/features/backup/model/drive_backup.dart';
import 'package:expense_tracker/src/features/settings/model/app_update.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:market/market_data.dart';
import 'package:vault/ledger_backup.dart';

/// The numbers and names the Kotlin jobs keep as mirrors of the app's:
/// each is held here to the Dart it mirrors,
/// so one changed alone fails a test, not the background backup, upload,
/// market fetch or update check on a phone. What can be handed over is
/// (`BackupRules.handover` hands the versions the app reads); what is a
/// limit the job keeps against a file the app wrote (the market hosts and
/// names, the update hosts) stays in Kotlin, as handing it over in that
/// same file would leave nothing to check against, and is held here.
///
/// A value of a ready.json of an older version (`V2_KEEP_*`,
/// `V4_READABLE`) is pinned to what that version handed, not to the app's
/// value now.
void main() {
  const kotlin = 'android/app/src';
  const main = '$kotlin/main/kotlin/io/github/swz0103/expensetracker';
  const sideload = '$kotlin/sideload/kotlin/io/github/swz0103/expensetracker';
  const vault = '../../infrastructure/vault/lib/src/ledger_backup';
  const backup = 'lib/src/features/backup/model';

  String read(String path) => File(path).readAsStringSync();

  /// The expression `NAME` is set to in [code]: `const val`, `val` or a
  /// Dart `static const`/`final`, up to the end of its line.
  String valueOf(String code, String name) {
    final m = RegExp(
      '(?:val|const|final)\\s+$name\\s*=\\s*(.+?);?\\s*\$',
      multiLine: true,
    ).firstMatch(code);
    expect(m, isNotNull, reason: '$name is not set');
    return m![1]!.trim();
  }

  /// [expr], a product of whole numbers (`8 * 1024 * 1024`, `1_048_576`).
  int whole(String expr) => expr
      .replaceAll('_', '')
      .split('*')
      .map((part) => int.parse(part.trim()))
      .reduce((a, b) => a * b);

  /// The text of the first quoted literal in [expr], escapes read.
  String text(String expr) {
    final m = RegExp(r'''(["'])((?:[^\\]|\\.)*?)\1''').firstMatch(expr)!;
    return m[2]!.replaceAllMapped(
      RegExp(r'\\(.)'),
      (e) => switch (e[1]) {
        'n' => '\n',
        't' => '\t',
        final other => other!,
      },
    );
  }

  /// Every quoted literal in [code].
  Set<String> texts(String code) => {
    for (final m in RegExp(r'''(["'])((?:[^\\]|\\.)*?)\1''').allMatches(code))
      m[2]!,
  };

  /// The body of the function or getter of [code] that starts at [start],
  /// up to the first blank line.
  String body(String code, String start) {
    final at = code.indexOf(start);
    expect(at, isNonNegative, reason: start);
    final end = code.indexOf('\n\n', at);
    return code.substring(at, end < 0 ? code.length : end);
  }

  group('BackupPlan.kt reads the backups the app writes', () {
    final plan = read('$main/BackupPlan.kt');
    final ledgerBackup = read('$vault/ledger_backup.dart');
    final lineage = read('$vault/book_lineage.dart');

    test('the magic and the format', () {
      expect(
        text(valueOf(plan, 'MAGIC')),
        text(valueOf(ledgerBackup, '_magic')),
      );
      expect(text(valueOf(plan, 'FORMAT')), BackupHeader.format);
    });

    test('a header of at most mostHeader, after the magic and length', () {
      expect(whole(valueOf(plan, 'MOST_HEADER')), LedgerBackup.mostHeader);
      expect(
        whole(valueOf(plan, 'HEAD_START')),
        LedgerBackup.headerReach - LedgerBackup.mostHeader,
      );
    });

    test('the lineage after its mark, written as the app writes it', () {
      expect(text(valueOf(plan, 'LINEAGE_MARK')), BookLineage.mark);
      expect(text(valueOf(plan, 'LINEAGE')), text(valueOf(lineage, '_form')));
    });

    test('the versions of a ready.json that handed none are those of '
        'then, and the app still reads them', () {
      final versions = RegExp(r'\d+')
          .allMatches(valueOf(plan, 'V4_READABLE'))
          .map((m) => int.parse(m[0]!));
      expect(versions.toSet(), {3, 4, 5});
      expect(BackupHeader.readable.containsAll(versions), isTrue);
    });

    test('a v2 count keeps the days, weeks and months of then', () {
      expect(whole(valueOf(plan, 'V2_KEEP_DAYS')), 7);
      expect(whole(valueOf(plan, 'V2_KEEP_WEEKS')), 4);
      expect(whole(valueOf(plan, 'V2_KEEP_MONTHS')), 6);
    });
  });

  test('DriveUploader.kt lists, marks and reads Drive as the app does', () {
    final uploader = read('$main/DriveUploader.kt');
    final drive = read('$backup/drive_backup.dart');
    expect(
      whole(valueOf(uploader, 'MOST_PAGES')),
      whole(valueOf(drive, '_mostPages')),
    );
    expect(text(valueOf(uploader, 'LINEAGE')), DriveBackup.lineageProperty);
    expect(text(valueOf(uploader, 'HELD_FIELDS')), DriveBackup.heldFields);
    expect(whole(valueOf(uploader, 'MAX_ANSWER')), IoDriveHttp.maxAnswerBytes);
    // The waits are named, and the app's own.
    expect(
      whole(valueOf(uploader, 'CONNECT_WAIT_MS')),
      BoundedHttps.connectionWait.inMilliseconds,
    );
    expect(
      whole(valueOf(uploader, 'ANSWER_WAIT_MS')),
      IoDriveHttp.answerWait.inMilliseconds,
    );
    expect(uploader, isNot(matches(RegExp(r'Timeout = \d'))));
    for (final (kt, dart) in [
      ('FOLDER_TYPE', '_folderType'),
      ('API', '_api'),
      ('UPLOAD', '_upload'),
    ]) {
      expect(
        text(valueOf(uploader, kt)),
        text(valueOf(drive, dart)),
        reason: kt,
      );
    }
  });

  test('MarketWorker.kt fetches what the app lists, capped as the app '
      'reads it', () {
    final worker = read('$main/MarketWorker.kt');
    expect(whole(valueOf(worker, 'LIMIT')), marketResponseLimit);
    // A list is judged by its day, in as much of its start as the app
    // reads.
    expect(whole(valueOf(worker, 'START')), listStartBytes);
    // In bytes, as the app counts it: the one capped
    // reader of the native side, on the body's bytes, not its characters.
    expect(body(worker, 'fun readCapped('), contains('InputStream'));
    expect(body(worker, 'fun readCapped('), contains('CappedCopy.answer'));
    // The job waits no less than the app (10 s a phase), and says why.
    final transport = read(
      '../../infrastructure/market/lib/src/market_adapters/io_transports.dart',
    );
    final seconds = int.parse(
      RegExp(r'seconds:\s*(\d+)')
          .firstMatch(valueOf(transport, 'timeout'))![1]!,
    );
    for (final name in ['CONNECT_WAIT_MS', 'READ_WAIT_MS']) {
      expect(
        whole(valueOf(worker, name)),
        greaterThanOrEqualTo(seconds * 1000),
        reason: name,
      );
    }
    expect(worker, isNot(matches(RegExp(r'Timeout = \d'))));
    final kept = CachedMarketTransport.kept;
    expect(texts(valueOf(worker, 'names')), kept.keys.toSet());
    expect(texts(valueOf(worker, 'hosts')), {
      for (final uri in kept.values) uri.host,
    });
  });

  test('a handler reads files and JSON only off the main thread', () {
    // What reads a file or parses JSON, called from a handler: only inside
    // the work an `OffMain` runs, never on the main thread it answers on.
    final io = RegExp(
      r'readText\(|readBytes\(|JSONObject\(|SummaryWidget\.updateAll|'
      r'BackupWorker\.schedule|MarketWorker\.schedule',
    );
    final offMain = RegExp(
      r'(?:offMain|OffMain\.\w+\([^)]*\))\.(?:answer|run)\(',
    );

    /// [code] without the blocks an `OffMain` runs: from the first `{`
    /// after each call, to the brace that closes it.
    String onMain(String code) {
      final out = StringBuffer();
      var from = 0;
      for (final m in offMain.allMatches(code)) {
        if (m.start < from) continue;
        out.write(code.substring(from, m.start));
        final open = code.indexOf('{', m.end);
        var depth = 0;
        var at = open;
        for (; at < code.length; at++) {
          if (code[at] == '{') depth++;
          if (code[at] == '}' && --depth == 0) break;
        }
        from = at + 1;
      }
      return out.toString() + code.substring(from.clamp(0, code.length));
    }

    final handlers = [
      for (final dir in [main, sideload])
        for (final f in Directory(dir).listSync())
          if (f.path.endsWith('Handler.kt')) f.path,
    ];
    expect(handlers, isNotEmpty);
    for (final path in handlers) {
      final found = io.allMatches(onMain(read(path))).map((m) => m[0]);
      expect(found, isEmpty, reason: path);
    }
    // The rule sees what it is for: the widgets' refresh off the main
    // thread is found when it is not.
    expect(
      io.hasMatch(onMain('fun f() { SummaryWidget.updateAll(context) }')),
      isTrue,
    );
    expect(
      io.hasMatch(
        onMain('offMain.answer(result, "w") { SummaryWidget.updateAll(c) }'),
      ),
      isFalse,
    );
  });

  test('UpdateWorker.kt reads update.json as the app does', () {
    final worker = read('$sideload/UpdateWorker.kt');
    expect(whole(valueOf(worker, 'MAX_INFO')), maxUpdateInfoBytes);
    expect(whole(valueOf(worker, 'MAX_REDIRECTS')), BoundedHttps.maxRedirects);
    final adapter = read('lib/src/app/android/update_adapter.dart');
    final follows = texts(body(worker, 'fun mayFollow('))..remove('https');
    expect(follows, texts(body(adapter, 'static bool _github(')));
  });
}
