import 'package:flutter/foundation.dart';
import 'package:ledger_entries/model.dart';
import 'package:shell/book.dart';

import 'fake_book.dart' as book show today;

/// The page's book and its frame: the day, amounts shown or not, and what
/// was opened.
final class FakeFrame extends ChangeNotifier
    implements BookView, BookEdits, ShellNav {
  FakeFrame({DateTime? today}) : today = today ?? book.today;

  @override
  final DateTime today;

  @override
  bool amountsHidden = false;

  /// What was asked of the frame, the entries by their note.
  final List<String> asked = [];

  void changed() => notifyListeners();

  @override
  Listenable watch(Set<BookTopic> topics) => this;

  @override
  void back() => asked.add('back');

  @override
  void showEntry(Entry entry) => asked.add('show ${entry.note}');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
