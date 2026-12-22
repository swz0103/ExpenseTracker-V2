import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_entries/model/goal.dart';
import 'package:ledger_entries/rules.dart' show RecordIssue, goalIssues;
import 'package:ledger_goals/src/feature/goals_looks.dart';
import 'package:ledger_goals/src/model/goals_book.dart';
import 'package:shell/book.dart';

/// A book of goals kept in a list, as the pages read and change it, by
/// the same rules as the app's; 2026-10-04 unless [today] says.
final class FakeGoals extends ChangeNotifier implements GoalsBook {
  FakeGoals(
    Iterable<Goal> goals, {
    DateTime? today,
    this.hidden = false,
    this.held = 1000000,
  }) : goals = [...goals],
       today = today ?? DateTime.utc(2026, 10, 4);

  @override
  final List<Goal> goals;

  @override
  DateTime today;

  /// Whether amounts are hidden.
  bool hidden;

  /// What the accounts hold in all.
  int held;

  /// What the pages asked of the frame and the looks, in order.
  final List<String> asked = [];

  /// What the calculator answers next.
  int? typed;

  @override
  Goal? goal(String id) => goals.where((g) => g.id == id).firstOrNull;

  @override
  String newId() => 'new${goals.length}';

  @override
  void save(Goal goal) {
    if (goalIssues(goal, currency: homeCode) case [final first, ...]) {
      throw StateError('$first');
    }
    final at = goals.indexWhere((g) => g.id == goal.id);
    at < 0 ? goals.add(goal) : goals[at] = goal;
    notifyListeners();
  }

  void Function() _swap(Goal was, Goal now) {
    save(now);
    return () => save(was);
  }

  @override
  void Function()? put(String id, int amount) {
    final was = goal(id);
    if (was == null || amount == 0) return null;
    return _swap(was, was.withPuts([...was.puts, GoalPut(today, amount)]));
  }

  @override
  void Function()? removePut(String id, GoalPut put) {
    final was = goal(id);
    if (was == null || !was.puts.contains(put)) return null;
    return _swap(was, was.withPuts([...was.puts]..remove(put)));
  }

  @override
  void Function()? setClosed(String id, {required bool closed}) {
    final was = goal(id);
    if (was == null || was.closed == closed) return null;
    return _swap(was, was.closedAt(closed ? today : null));
  }

  @override
  void Function()? removeGoal(String id) {
    final at = goals.indexWhere((g) => g.id == id);
    if (at < 0) return null;
    final was = goals.removeAt(at);
    notifyListeners();
    return () {
      goals.insert(at, was);
      notifyListeners();
    };
  }
}

/// The page's book, its changes and its frame over [goals], noting what
/// was asked of the frame.
final class FakeFrame implements BookView, BookEdits, ShellNav {
  FakeFrame(this.goals);

  final FakeGoals goals;

  /// The topics the pages listen to.
  final Set<BookTopic> watched = {};

  @override
  Listenable watch(Set<BookTopic> topics) {
    watched.addAll(topics);
    return goals;
  }

  @override
  DateTime get today => goals.today;

  @override
  bool get amountsHidden => goals.hidden;

  /// One bank account, holding all there is, and a card that owes.
  @override
  List<BookAccount> openAccounts(AccountKind kind) => switch (kind) {
    AccountKind.bank => const [
      BookAccount(
        id: 'bank',
        name: '日常銀行',
        kind: AccountKind.bank,
        currency: homeCode,
      ),
    ],
    AccountKind.card => throw StateError('no part of what the goals share'),
    _ => const [],
  };

  @override
  int worthOf(String account) => goals.held;

  @override
  String explain(RecordIssue issue) => '說明 ${issue.runtimeType}';

  @override
  void back() => goals.asked.add('back');

  @override
  void open(PageKey page, {String? id}) =>
      goals.asked.add('open ${page.value} $id');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The app's looks, drawn plainly: the calculator answers
/// [FakeGoals.typed], and a refusal is noted.
GoalsLooks looksOf(FakeGoals goals) => GoalsLooks(
  glyphOf: (icon) => Glyph.values.byName(icon),
  calculator:
      (context, {required title, required initial, required color}) async {
        goals.asked.add('type $title $initial');
        return goals.typed;
      },
  amountTap: ({
    required label,
    required onTap,
    required minor,
    required currency,
  }) => TextButton(onPressed: onTap, child: Text('$label $minor')),
  refusalShown: (context, command) {
    try {
      command();
      return true;
    } on StateError {
      goals.asked.add('refused');
      return false;
    }
  },
);

/// [goals] as a page is given them.
GoalsScope scopeOf(FakeGoals goals) {
  final frame = FakeFrame(goals);
  return GoalsScope(
    PageContext(book: frame, edits: frame, nav: frame),
    goals,
    looksOf(goals),
  );
}

/// [child] on a screen of 360 dp, tall enough for the whole of it.
Future<void> onScreen(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(1080, 4800);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: appTheme(),
      home: Scaffold(body: SafeArea(child: child)),
    ),
  );
  await tester.pumpAndSettle();
}

/// Presses 復原 on the note at the foot.
Future<void> undo(WidgetTester tester) async {
  await tester.tap(find.textContaining('復原'));
  await tester.pumpAndSettle();
}

/// The words of every Pill on screen.
List<String> pills(WidgetTester tester) => [
  for (final pill in tester.widgetList<Pill>(find.byType(Pill))) pill.text,
];
