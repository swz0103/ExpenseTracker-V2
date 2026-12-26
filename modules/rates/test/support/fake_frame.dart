import 'package:shell/book.dart';

/// The page's frame: what was opened from it.
final class FakeFrame implements BookView, BookEdits, ShellNav {
  final List<String> asked = [];

  @override
  void back() => asked.add('back');

  @override
  void open(PageKey page, {String? id}) => asked.add('$page $id');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
