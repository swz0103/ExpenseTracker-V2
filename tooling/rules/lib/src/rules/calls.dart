import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';

import '../engine.dart';

/// A call written `target.name(args)` or `name(args)`, whether the syntax
/// tree has it as a method invocation or as a constructor call. Without
/// resolution `DateTime.now()` is a method invocation, and `new
/// DateTime.now()` an instance creation; both come out as target
/// `DateTime`, name `now`. An unnamed constructor call `Stopwatch()` comes
/// out as target null, name `Stopwatch`. Through an import prefix,
/// `core.DateTime.now()` is target `DateTime` too; and the tear-off
/// `DateTime.now` (or `core.DateTime.now`), handed on to be called later,
/// comes out as that call with no arguments.
final class Call {
  const Call(this.target, this.name, this.node, this.arguments);

  final String? target;
  final String name;
  final AstNode node;
  final List<Argument> arguments;

  bool matches(String? targetName, String callName) =>
      target == targetName && name == callName;
}

final class _Calls extends RecursiveAstVisitor<void> {
  final found = <Call>[];

  @override
  void visitMethodInvocation(MethodInvocation node) {
    found.add(
      Call(
        _nameOf(node.target),
        node.methodName.name,
        node,
        node.argumentList.arguments,
      ),
    );
    super.visitMethodInvocation(node);
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    final namedType = node.constructorName.type;
    final type = namedType.name.lexeme;
    final named = node.constructorName.name?.name;
    // Unresolved, `new DateTime.now()` has `DateTime` as an import prefix.
    final prefix = namedType.importPrefix?.name.lexeme;
    found.add(
      Call(
        named != null ? type : prefix,
        named ?? type,
        node,
        node.argumentList.arguments,
      ),
    );
    super.visitInstanceCreationExpression(node);
  }

  @override
  void visitPrefixedIdentifier(PrefixedIdentifier node) {
    _tearOff(node, node.prefix, node.identifier);
    super.visitPrefixedIdentifier(node);
  }

  @override
  void visitPropertyAccess(PropertyAccess node) {
    _tearOff(node, node.target, node.propertyName);
    super.visitPropertyAccess(node);
  }

  /// `DateTime.now` read without a call: the clock, handed on.
  void _tearOff(Expression node, Expression? target, SimpleIdentifier name) {
    if (name.name == 'now' && _nameOf(target) == 'DateTime') {
      found.add(Call('DateTime', 'now', node, const []));
    }
  }

  /// The name a call is made on: `DateTime` of `DateTime` and of
  /// `core.DateTime`.
  static String? _nameOf(Expression? target) => switch (target) {
    SimpleIdentifier(:final name) => name,
    PrefixedIdentifier(:final identifier) => identifier.name,
    PropertyAccess(:final propertyName) => propertyName.name,
    _ => null,
  };
}

/// Every call in [file], in source order of discovery.
List<Call> callsIn(SourceFile file) {
  final visitor = _Calls();
  file.unit.accept(visitor);
  return visitor.found;
}

/// Whether [call] is `DateTime.now()`.
bool isDateTimeNow(Call call) => call.matches('DateTime', 'now');
