import 'dart:math';

import 'package:expense_tracker/src/features/backup/model/backup_keeping.dart';
import 'package:flutter_test/flutter_test.dart';

/// A simulator with fixed seeds, whose oracle knows nothing of revisions'
/// order or of which backups stay: it follows each book's real history
/// (which state holds which) and asks, after every prune, whether a backup
/// still holds
///
/// - the last state the phone that wrote it backed up, always;
/// - while the folder has seen no more than four histories, which the five
///   kept can all stand for: the last state every phone backed up, and the
///   state a book stood at before each of its restores (a restore made by
///   mistake is undone from it). One backed up by a version before backups
///   carried their history, told apart by its day alone, goes only where
///   five others stand,
///
/// across two phones writing into one folder, restores, clocks set a year
/// on or back, such older versions (whose own rules prune what they write,
/// so not here), and headers that cannot be read.
void main() {
  for (final mode in ['all', 'noclock', 'clean']) {
    test('a phone\'s newest, and the book before each of its restores, '
        'held ($mode)', () {
      var prunes = 0;
      var all = 0;
      for (var seed = 0; seed < 150; seed++) {
        final lives = _Lives(seed, mode);
        prunes += lives.run();
        all += lives.checkedWhole;
      }
      expect(prunes, greaterThan(10000));
      expect(all, greaterThan(3000));
    });
  }
}

/// A state of a book: [rev] of the history [line], which the backup of it
/// carries when [tagged].
final class _State {
  _State(this.line, this.rev, {this.tagged = true});
  final String line;
  final int rev;
  final bool tagged;

  @override
  String toString() => '$line@$rev';
}

final class _File {
  _File(this.state, this.at);
  final _State state;
  final DateTime at;
  bool unread = false;
}

final class _Phone {
  _Phone(this.name, this.line, this.rev, {this.legacy = false});
  final String name;
  String line;
  int rev;
  int offset = 0;
  bool legacy;

  /// The state it backed up last since its book began or was restored.
  _State? lastBacked;
}

final class _Lives {
  _Lives(this.seed, this.mode) : _random = Random(seed);
  final int seed;
  final String mode;
  final Random _random;

  /// Each history's parent: the state it was restored from.
  final _parent = <String, _State?>{};
  var _lines = 0;

  /// How many prunes were asked for every phone and restore.
  var checkedWhole = 0;

  String _newLine(_State? parent) {
    final id = 'l${_lines++}';
    _parent[id] = parent;
    return id;
  }

  /// Whether [a] holds everything [b] does.
  bool _holds(_State a, _State b) {
    _State? s = a;
    while (s != null) {
      if (s.line == b.line && s.rev >= b.rev) return true;
      s = _parent[s.line];
    }
    return false;
  }

  int run() {
    final r = _random;
    final files = <_File>[];
    final base = DateTime.utc(2026, 1, 5, 12);
    final a = _Phone(
      'A',
      _newLine(null),
      0,
      legacy: mode == 'all' && r.nextDouble() < 0.3,
    );
    final phones = [a];
    final abandoned = <_State>[];
    var prunes = 0;
    final days = 40 + r.nextInt(300);
    for (var day = 0; day < days; day++) {
      for (final p in phones) {
        if (p.legacy && r.nextDouble() < 0.03) p.legacy = false;
      }
      if (phones.length == 1 && files.isNotEmpty && r.nextDouble() < 0.01) {
        final from = files[r.nextInt(files.length)].state;
        phones.add(_Phone('B', _newLine(from), from.rev + 1));
      }
      for (final p in phones) {
        final c = r.nextDouble();
        if (mode == 'noclock') {
        } else if (c < 0.02) {
          p.offset = -(1 + r.nextInt(400));
        } else if (c < 0.04) {
          p.offset = 1 + r.nextInt(400);
        } else if (c < 0.10) {
          p.offset = 0;
        }
        if (files.isNotEmpty && r.nextDouble() < 0.02) {
          final readable = files.where((f) => !f.unread).toList();
          if (readable.isNotEmpty) {
            final from = r.nextBool()
                ? readable[r.nextInt(readable.length)]
                : readable.reduce((x, y) => x.at.isAfter(y.at) ? x : y);
            if (p.lastBacked case final last?) abandoned.add(last);
            p
              ..line = _newLine(from.state)
              ..rev = max(p.rev, from.state.rev) + 1
              ..lastBacked = null;
          }
        }
        if (r.nextDouble() < 0.7) p.rev += 1 + r.nextInt(5);
        if (p.rev == p.lastBacked?.rev || r.nextDouble() >= 0.85) continue;
        final at = base.add(
          Duration(days: day + p.offset, minutes: r.nextInt(600)),
        );
        final written = _File(_State(p.line, p.rev, tagged: !p.legacy), at);
        files.add(written);
        p.lastBacked = written.state;
        if (mode != 'clean' && r.nextDouble() < 0.02 && files.length > 1) {
          files[r.nextInt(files.length - 1)].unread = true;
        }
        if (p.legacy) continue;
        final gone = BackupKeeping.beyond<_File>([
          for (final f in files)
            (
              item: f,
              revision: f.unread ? null : f.state.rev,
              at: f.at,
              lineage: f.unread || !f.state.tagged ? null : f.state.line,
            ),
        ], written: (f) => identical(f, written));
        files.removeWhere(gone.contains);
        prunes++;
        bool held(_State s) => files.any((f) => _holds(f.state, s));
        String where() => 'seed $seed $mode day $day ${p.name}';
        if (!held(written.state)) fail('${written.state} gone: ${where()}');
        if (_lines > 4) continue;
        final full = files.where((f) => !f.unread).length == BackupKeeping.most;
        bool madeRoom(_State s) => !s.tagged && full;
        checkedWhole++;
        for (final o in phones) {
          final last = o.lastBacked;
          if (last != null && !held(last) && !madeRoom(last)) {
            fail('${o.name}\'s newest $last gone: ${where()}');
          }
        }
        for (final s in abandoned) {
          if (!held(s) && !madeRoom(s)) {
            fail('$s, before a restore, gone: ${where()}');
          }
        }
      }
    }
    return prunes;
  }
}
