import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:path/path.dart' as p;

import '../config.dart';
import '../engine.dart';

/// D2: a library is one file; `part` splits one thing into pieces that
/// cannot be read or tested apart.
///
/// Known noise: none; every `part` and `part of` directive counts 1.
final class NoPart extends FileRule {
  const NoPart();

  @override
  String get id => 'D2-no-part';

  @override
  String get purpose => 'a file uses part or part of';

  @override
  bool appliesTo(SourceFile file) => isScreenCode(file.path);

  @override
  List<Violation> checkFile(SourceFile file) => [
    for (final d in file.unit.directives)
      if (d is PartDirective || d is PartOfDirective)
        Violation(
          id,
          file.path,
          file.lineOfNode(d),
          d is PartDirective ? 'part directive' : 'part of directive',
        ),
  ];
}

final class _Handling extends RecursiveAstVisitor<void> {
  var handled = false;

  /// A closure made in the catch runs later, if ever: what it throws or
  /// records does not handle the error caught here.
  @override
  void visitFunctionExpression(FunctionExpression node) {}

  @override
  void visitRethrowExpression(RethrowExpression node) => handled = true;

  @override
  void visitThrowExpression(ThrowExpression node) => handled = true;

  @override
  void visitMethodInvocation(MethodInvocation node) {
    const reporters = {'record', 'report', 'completeError'};
    if (reporters.contains(node.methodName.name) ||
        (node.target?.toSource().contains('ErrorLog') ?? false) ||
        node.methodName.name == 'ErrorLog') {
      handled = true;
    }
    super.visitMethodInvocation(node);
  }
}

final class _Catches extends RecursiveAstVisitor<void> {
  final unhandled = <CatchClause>[];

  @override
  void visitCatchClause(CatchClause node) {
    final handling = _Handling();
    node.body.accept(handling);
    if (!handling.handled) unhandled.add(node);
    super.visitCatchClause(node);
  }
}

/// E1: a caught error is passed on or recorded, never swallowed.
///
/// Known noise: a catch that deliberately ignores an expected failure
/// (a parse that may fail, a missing optional file) is flagged; a catch
/// that handles the error by returning a fallback after logging by another
/// name is flagged; any method called `record` or `report` counts as
/// recording, whatever it does.
final class CatchHandled extends FileRule {
  const CatchHandled();

  @override
  String get id => 'E1-catch-handled';

  @override
  String get purpose =>
      'a catch clause neither rethrows, throws nor records the error';

  @override
  bool appliesTo(SourceFile file) => isScreenCode(file.path);

  @override
  List<Violation> checkFile(SourceFile file) {
    final visitor = _Catches();
    file.unit.accept(visitor);
    return [
      for (final c in visitor.unhandled)
        Violation(
          id,
          file.path,
          file.lineOfNode(c),
          'error caught and not handled',
        ),
    ];
  }
}

/// C1: every unit of the pure packages and every feature has a test.
///
/// (a) A file `lib/src/**/<name>.dart` of core or domain, or any file
/// under `lib/` of a ledger subject package (`packages/ledger/<subject>`),
/// needs a `<name>_test.dart` anywhere under the package's `test/`. (b) A feature
/// folder needs at least one `*_test.dart` under its test folder.
///
/// Known noise: matching by file name only. A file tested through another
/// file's test is flagged; a test that merely shares the name passes;
/// files with no logic of their own (barrels, constants) are flagged.
final class TestsExist extends Rule {
  const TestsExist();

  @override
  String get id => 'C1-tests-exist';

  @override
  String get purpose =>
      'a core/domain/ledger package file or a feature has no test file';

  @override
  List<Violation> check(Project project) {
    final found = <Violation>[];
    final paths = [for (final f in project.files) f.path];
    for (final pkg in purePackages) {
      final testNames = {
        for (final path in paths)
          if (path.startsWith('$pkg/test/')) p.posix.basename(path),
      };
      for (final path in paths) {
        if (!path.startsWith('$pkg/lib/src/')) continue;
        final base = p.posix.basenameWithoutExtension(path);
        if (!testNames.contains('${base}_test.dart')) {
          found.add(
            Violation(id, path, 1, 'no ${base}_test.dart under $pkg/test'),
          );
        }
      }
    }
    // A ledger subject package or a module: every file of its lib/,
    // folders and all; of a module, not its entry files, which only
    // export.
    final ledgerPackages = {
      for (final path in paths)
        if (ledgerPackageOf(path) ?? modulePackageOf(path) case final pkg?) pkg,
    };
    for (final pkg in ledgerPackages) {
      final testNames = {
        for (final path in paths)
          if (path.startsWith('$pkg/test/')) p.posix.basename(path),
      };
      for (final path in paths) {
        if (!path.startsWith('$pkg/lib/')) continue;
        if (modulePackageOf(path) != null &&
            !path.substring('$pkg/lib/'.length).contains('/')) {
          continue;
        }
        final base = p.posix.basenameWithoutExtension(path);
        if (!testNames.contains('${base}_test.dart')) {
          found.add(
            Violation(id, path, 1, 'no ${base}_test.dart under $pkg/test'),
          );
        }
      }
    }
    final features = <String>{
      for (final path in paths)
        if (path.startsWith('$featuresDir/') &&
            path.substring(featuresDir.length + 1).contains('/'))
          path.substring(featuresDir.length + 1).split('/').first,
    };
    for (final name in features) {
      final dir = '$featureTestsDir/$name/';
      final tested = paths.any(
        (x) => x.startsWith(dir) && x.endsWith('_test.dart'),
      );
      if (!tested) {
        found.add(
          Violation(id, '$featuresDir/$name', 1, 'no *_test.dart under $dir'),
        );
      }
    }
    return found;
  }
}

/// Whether [node] is a call of the error log's `record`: the app's
/// `ErrorLog.instance.record`, a `log.record` handed the log, or a
/// module's `looks.record`, which records in the app's log.
bool _isErrorRecord(MethodInvocation node) {
  if (node.methodName.name != 'record') return false;
  final target = node.target?.toSource();
  if (target == null) return false;
  final last = target.split('.').last;
  return target == 'ErrorLog.instance' || last == 'log' || last == 'looks';
}

final class _Records extends RecursiveAstVisitor<void> {
  _Records(this.file, this.id);

  final SourceFile file;
  final String id;
  final found = <Violation>[];

  /// The catch clauses around the node visited, innermost last.
  final _catches = <CatchClause>[];

  @override
  void visitCatchClause(CatchClause node) {
    _catches.add(node);
    super.visitCatchClause(node);
    _catches.removeLast();
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (_isErrorRecord(node)) {
      final args = node.argumentList.arguments;
      if (args.isNotEmpty && args.first is StringLiteral) {
        found.add(
          Violation(
            id,
            file.path,
            file.lineOfNode(node),
            'error-log label written inline: use a named constant',
          ),
        );
      }
      final names = {
        for (final a in args)
          if (a is SimpleIdentifier) a.name,
      };
      // Recorded in a catch: what is recorded comes of its error (the
      // error, or a fault made of it), so its stack goes with it.
      final stack = _catches.lastOrNull?.stackTraceParameter?.name.lexeme;
      if (_catches.isNotEmpty && (stack == null || !names.contains(stack))) {
        found.add(
          Violation(
            id,
            file.path,
            file.lineOfNode(node),
            "the catch's stack trace not recorded with its error",
          ),
        );
      }
    }
    super.visitMethodInvocation(node);
  }
}

/// E2: what the error log keeps can be grouped and traced. Its label is
/// a named constant (the app's `ErrorSteps`, a module's own words), so a
/// step is spelled once and one fault never splits into two rows of
/// 設定 › 關於 › 診斷; and a caught error is recorded with its catch's
/// stack trace (`catch (error, stack)`), so the diagnostics a person
/// sends say where it came from.
///
/// Known noise: only calls written `ErrorLog.instance.record`,
/// `….log.record` or `….looks.record` are read; a label held in a
/// variable passes whatever it holds; an error recorded outside a catch
/// clause (an `onError` callback) is not checked for its stack.
final class ErrorRecords extends FileRule {
  const ErrorRecords();

  @override
  String get id => 'E2-error-records';

  @override
  String get purpose =>
      'an error-log label written inline, or a caught stack not recorded';

  @override
  bool appliesTo(SourceFile file) => isScreenCode(file.path);

  @override
  List<Violation> checkFile(SourceFile file) {
    final visitor = _Records(file, id);
    file.unit.accept(visitor);
    return visitor.found;
  }
}

/// The top-level functions, methods and constructors of a unit, each with
/// its name; what they hold (local functions, closures) is not visited.
final class _Declarations extends RecursiveAstVisitor<void> {
  final found = <(AnnotatedNode, String)>[];

  @override
  void visitFunctionDeclaration(FunctionDeclaration node) {
    if (node.parent is CompilationUnit) found.add((node, node.name.lexeme));
  }

  @override
  void visitMethodDeclaration(MethodDeclaration node) =>
      found.add((node, node.name.lexeme));

  @override
  void visitConstructorDeclaration(ConstructorDeclaration node) =>
      found.add((node, node.name?.lexeme ?? 'the constructor'));
}

/// The top-level functions, methods and constructors of [unit], each with
/// its name.
List<(AnnotatedNode, String)> _declarationsOf(CompilationUnit unit) {
  final declarations = _Declarations();
  unit.accept(declarations);
  return declarations.found;
}

/// D3: a function, method or constructor of the code (any `lib/`) is at
/// most [functionGuide] lines, from its signature to its closing brace,
/// unless a comment right above it (or among its doc comment and
/// annotations) says why it is one: `// Exception to function length:
/// <why>`. Split by what it does, not to land just under the
/// guide.
///
/// Known noise: a long table or switch that is data, not steps, counts
/// until it is excused; local functions are counted inside the one that
/// holds them, not apart.
final class FunctionLength extends FileRule {
  const FunctionLength();

  @override
  String get id => 'D3-function-length';

  @override
  String get purpose =>
      'a function longer than $functionGuide lines with no excuse beside it';

  @override
  bool appliesTo(SourceFile file) => file.path.contains('/lib/');

  @override
  List<Violation> checkFile(SourceFile file) {
    final lines = file.content.split('\n');
    final found = <Violation>[];
    for (final (node, name) in _declarationsOf(file.unit)) {
      final start = file.lineOf(node.firstTokenAfterCommentAndMetadata.offset);
      final length = file.lineOf(node.end) - start + 1;
      if (length <= functionGuide) continue;
      if (_excused(lines, file.lineOf(node.offset), start)) continue;
      found.add(
        Violation(
          id,
          file.path,
          start,
          '$name is $length lines: split it by what it does, '
          'or say why it is one',
        ),
      );
    }
    return found;
  }

  /// Whether the comment lines right above line [from] (1-based), or the
  /// lines from it to the signature's line [to], hold the excuse.
  static bool _excused(List<String> lines, int from, int to) {
    // The words alone excuse nothing: a reason follows them.
    final excuse = RegExp(r'Exception to function length: *\S');
    var first = from - 1;
    while (first > 0 && lines[first - 1].trimLeft().startsWith('//')) {
      first--;
    }
    return lines.sublist(first, to).any(excuse.hasMatch);
  }
}

/// The ways a function's body may go: one, and one more for each branch,
/// loop, catch and `&&`, `||` or `??` in it. A switch is one, however many
/// cases it has: a table read at a glance, whose length D3 looks at; what
/// its cases hold is counted.
final class _Branches extends RecursiveAstVisitor<void> {
  var count = 1;

  @override
  void visitIfStatement(IfStatement node) {
    count++;
    super.visitIfStatement(node);
  }

  @override
  void visitIfElement(IfElement node) {
    count++;
    super.visitIfElement(node);
  }

  @override
  void visitForStatement(ForStatement node) {
    count++;
    super.visitForStatement(node);
  }

  @override
  void visitForElement(ForElement node) {
    count++;
    super.visitForElement(node);
  }

  @override
  void visitWhileStatement(WhileStatement node) {
    count++;
    super.visitWhileStatement(node);
  }

  @override
  void visitDoStatement(DoStatement node) {
    count++;
    super.visitDoStatement(node);
  }

  @override
  void visitCatchClause(CatchClause node) {
    count++;
    super.visitCatchClause(node);
  }

  @override
  void visitConditionalExpression(ConditionalExpression node) {
    count++;
    super.visitConditionalExpression(node);
  }

  @override
  void visitSwitchStatement(SwitchStatement node) {
    count++;
    super.visitSwitchStatement(node);
  }

  @override
  void visitSwitchExpression(SwitchExpression node) {
    count++;
    super.visitSwitchExpression(node);
  }

  @override
  void visitBinaryExpression(BinaryExpression node) {
    if (const {'&&', '||', '??'}.contains(node.operator.lexeme)) count++;
    super.visitBinaryExpression(node);
  }
}

/// D4: a function, method or constructor of the code (any `lib/`) goes at
/// most [branchGuide] ways ([_Branches]), so what it decides can be read,
/// and tested, a step at a time. Split it by what each part decides.
///
/// Known noise: a list of checks side by side, each on its own, counts as
/// much as ones nested in each other; local functions and closures are
/// counted inside the one that holds them, not apart.
final class FunctionBranches extends FileRule {
  const FunctionBranches();

  @override
  String get id => 'D4-function-branches';

  @override
  String get purpose => 'a function that may go more than $branchGuide ways';

  @override
  bool appliesTo(SourceFile file) => file.path.contains('/lib/');

  @override
  List<Violation> checkFile(SourceFile file) {
    final found = <Violation>[];
    for (final (node, name) in _declarationsOf(file.unit)) {
      final branches = _Branches();
      node.accept(branches);
      if (branches.count <= branchGuide) continue;
      found.add(
        Violation(
          id,
          file.path,
          file.lineOf(node.firstTokenAfterCommentAndMetadata.offset),
          '$name may go ${branches.count} ways: split it by what it decides',
        ),
      );
    }
    return found;
  }
}
