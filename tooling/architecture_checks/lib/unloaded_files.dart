/// The files of a package's `lib/` that no test loaded (TST-04): an lcov
/// report lists only the libraries the tests loaded, so a file no test
/// imports at all was left out of the figure instead of counted as
/// uncovered, and a new file without any test raised nothing.
library;

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/source/line_info.dart';
import 'package:path/path.dart' as p;

/// The lines of [source] the Dart VM would count as executable, as near
/// as the syntax tells: the first line of each statement, of each
/// expression body, of each constructor initializer, and of each
/// initializer of a field or variable that is not constant (a constant is
/// worked out by the compiler, never run). A file of only directives,
/// constants, typedefs and abstract declarations has none, like the
/// files an lcov report leaves out though a test loaded them.
Set<int> executableLines(String source) {
  final unit = parseString(content: source, throwIfDiagnostics: false).unit;
  final lines = <int>{};
  unit.accept(_Executable(lines, unit.lineInfo));
  return lines;
}

class _Executable extends GeneralizingAstVisitor<void> {
  _Executable(this.lines, this.info);

  final Set<int> lines;
  final LineInfo info;

  void _mark(AstNode node) =>
      lines.add(info.getLocation(node.offset).lineNumber);

  @override
  void visitStatement(Statement node) {
    if (node is! Block) _mark(node);
    super.visitStatement(node);
  }

  @override
  void visitExpressionFunctionBody(ExpressionFunctionBody node) {
    _mark(node.expression);
    super.visitExpressionFunctionBody(node);
  }

  @override
  void visitConstructorFieldInitializer(ConstructorFieldInitializer node) {
    _mark(node);
    super.visitConstructorFieldInitializer(node);
  }

  @override
  void visitSuperConstructorInvocation(SuperConstructorInvocation node) {
    _mark(node);
    super.visitSuperConstructorInvocation(node);
  }

  @override
  void visitVariableDeclaration(VariableDeclaration node) {
    final list = node.parent;
    final constant = list is VariableDeclarationList && list.isConst;
    if (node.initializer != null && !constant) _mark(node);
    super.visitVariableDeclaration(node);
  }
}

/// The package-relative path (`lib/...`) of an lcov `SF:` entry, written
/// either relative to the package (flutter test) or absolute (dart test).
String lcovPath(String entry, String packageDir) {
  final path = entry.replaceAll(r'\', '/');
  if (!p.posix.isAbsolute(path) && !p.windows.isAbsolute(entry)) return path;
  return p.posix.relative(
    path,
    from: p.normalize(packageDir).replaceAll(r'\', '/'),
  );
}

/// Every file of [library] (package-relative path → source) the report
/// does not list, with the lines it would count as executable; the files
/// with none are left out.
Map<String, int> unloadedFiles(
  Map<String, String> library,
  Set<String> reported,
) => {
  for (final MapEntry(key: path, value: source) in library.entries)
    if (!reported.contains(path))
      if (executableLines(source).length case final n when n > 0) path: n,
};
