import 'package:flutter/foundation.dart';
import 'package:shell/book.dart';

import 'fake_reads.dart' as book show today;

/// The page's book and its frame: amounts shown or not, and the picture
/// last handed over to be saved.
final class FakeFrame extends ChangeNotifier
    implements BookView, BookEdits, ShellNav {
  FakeFrame({this.canSave = true});

  final bool canSave;

  bool hidden = false;

  /// What was asked of the frame, and the pictures saved, by name.
  final List<String> asked = [];
  final Map<String, List<int>> saved = {};

  /// What the next save comes to: kept, given up, or an error.
  bool keeps = true;
  Error? fails;

  /// How many times a picture was handed over.
  var tries = 0;

  void hide() {
    hidden = true;
    notifyListeners();
  }

  void changed() => notifyListeners();

  @override
  Listenable watch(Set<BookTopic> topics) => this;

  @override
  DateTime get today => book.today;

  @override
  bool get amountsHidden => hidden;

  @override
  void back() => asked.add('back');

  @override
  Future<bool> Function(String name, List<int> bytes)? get saveFile =>
      canSave ? _save : null;

  Future<bool> _save(String name, List<int> bytes) async {
    tries++;
    if (fails case final error?) throw error;
    saved[name] = bytes;
    return keeps;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
