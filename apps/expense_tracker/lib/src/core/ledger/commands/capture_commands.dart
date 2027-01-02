import 'package:ledger_entries/rules.dart' show captureIssues;

import '../cache/topic.dart';
import '../models/models.dart';
import '../persistence/write_batch.dart';
import '../repositories/account_repository.dart';
import '../repositories/capture_repository.dart';
import '../repositories/entry_repository.dart';
import '../repositories/trash_repository.dart';
import 'command_context.dart';
import 'entry_commands.dart';
import 'undo.dart';

/// Writes the purchases read from outside the book (自動帶入): heard of,
/// booked, or left out. Hearing of one changes no figure; only [book]
/// writes an entry.
final class CaptureCommands {
  CaptureCommands({
    required this._context,
    required this._captures,
    required this._entries,
    required ({AccountReader accounts, EntryReader entries, TrashReader trash})
    book,
  }) : _accounts = book.accounts,
       _book = book.entries,
       _trash = book.trash;

  final CommandContext _context;
  final CaptureRepository _captures;
  final EntryCommands _entries;
  final AccountReader _accounts;
  final EntryReader _book;
  final TrashReader _trash;

  /// Keeps each of [heard] to be booked, and returns those new to the
  /// book. One read before is let go; one that tells of a purchase the
  /// book has heard of elsewhere ([Capture.sameAs]), or given as that one
  /// by its id, is only added to where that was heard; one the rules
  /// refuse is left out.
  List<Capture> hear(Iterable<Capture> heard) {
    final known = {
      for (final c in _captures.all)
        for (final s in c.sources) s.id,
    };
    final cards = CardDigits([for (final a in _accounts.all) a.fours]);
    final fresh = <String>[];
    final changed = <String>{};
    for (final capture in heard) {
      if (capture.sources.every((s) => known.contains(s.id))) continue;
      if (captureIssues(capture, currency: homeCode).isNotEmpty) continue;
      final same =
          _captures.byId(capture.id) ??
          _captures.all.where((c) => capture.sameAs(c, cards)).firstOrNull;
      _captures.put(same?.heardAs(capture) ?? capture);
      known.addAll([for (final s in capture.sources) s.id]);
      changed.add(same?.id ?? capture.id);
      if (same == null) fresh.add(capture.id);
    }
    if (changed.isNotEmpty) _tell(changed);
    return [for (final id in fresh) _captures.byId(id)!];
  }

  /// Books each of [entries], the entry of a capture ([Capture.entryId]),
  /// all or none, and marks the captures booked; one in the book already
  /// is only marked. Written in the order they were spent, whatever the
  /// order given (通知匣 lists the latest first): a day's entries are
  /// listed by the order written, the last one on top. The [Undo] takes
  /// them out again, to wait as before.
  /// Throws a `RecordRefused` for one the write rules refuse.
  Undo book(List<Entry> entries) {
    final undo = _entries.addAll([
      for (final e in _asSpent(entries))
        if (_book.byId(e.id) == null) e,
    ]);
    final ids = [for (final e in entries) ?_captures.ofEntry(e.id)?.id];
    final back = _move(ids, CaptureState.booked);
    return () {
      undo();
      // One whose entry stayed (changed since) is still booked.
      back?.call();
    };
  }

  /// [entries] by when their captures were spent, the earliest first;
  /// those of one moment in the order given.
  List<Entry> _asSpent(List<Entry> entries) {
    final spent =
        [
          for (final (i, e) in entries.indexed)
            (at: _captures.ofEntry(e.id)?.at ?? e.date, place: i, entry: e),
        ]..sort((a, b) {
          final byTime = a.at.compareTo(b.at);
          return byTime != 0 ? byTime : a.place.compareTo(b.place);
        });
    return [for (final s in spent) s.entry];
  }

  /// Leaves out the captures [ids]: no entry is written of them. The
  /// [Undo] has them wait again; null when none was waiting.
  Undo? ignore(Iterable<String> ids) => _move([
    for (final id in ids)
      if (_captures.byId(id)?.state == CaptureState.waiting) id,
  ], CaptureState.ignored);

  /// Marks booked the captures the entries [ids] were written of in 記一筆
  /// ([Capture.entryId]); the [Undo], once those entries are out of the
  /// book, has them wait again. Null when none was of a capture.
  Undo? settle(Iterable<String> ids) => _move([
    for (final id in ids) ?_captures.ofEntry(id)?.id,
  ], CaptureState.booked);

  /// Whether the capture [id], done with, can wait again: not while its
  /// entry is in the book, or in the trash, from where it is put back.
  bool canAskAgain(String id) {
    final capture = _captures.byId(id);
    return capture != null &&
        capture.state != CaptureState.waiting &&
        _unwritten(capture);
  }

  /// Whether the entry of [capture] is neither in the book nor in the
  /// trash, so booking it writes no second one of its id.
  bool _unwritten(Capture capture) =>
      _book.byId(capture.entryId) == null &&
      !_trash.all.any((t) => t.entry.id == capture.entryId);

  /// Has the capture [id], done with, wait again; null when it cannot
  /// ([canAskAgain]).
  Undo? askAgain(String id) =>
      canAskAgain(id) ? _move([id], CaptureState.waiting) : null;

  /// Moves the captures [ids] to [state]; what moves them back to how
  /// they stood, but for one with its entry in the book or the trash.
  Undo? _move(List<String> ids, CaptureState state) {
    final before = {
      for (final id in ids)
        if (_captures.byId(id) case final c? when c.state != state) id: c.state,
    };
    if (before.isEmpty) return null;
    before.forEach((id, _) {
      _captures.put(_captures.byId(id)!.inState(state));
    });
    _tell(before.keys);
    return () {
      final back = [
        for (final MapEntry(key: id, value: was) in before.entries)
          if (_captures.byId(id) case final c?
              when c.state == state && _unwritten(c))
            c.inState(was),
      ];
      if (back.isEmpty) return;
      back.forEach(_captures.put);
      _tell([for (final c in back) c.id]);
    };
  }

  void _tell(Iterable<String> ids) {
    _context.changed(const {Topic.captures});
    _context.keep(
      WriteBatch(captures: [for (final id in ids) _captures.byId(id)!]),
    );
  }
}
