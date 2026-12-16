import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// ADR-0008 point 6: `Ledger` is wiring. Past its Readers, Services and
/// Commands it keeps at most [_limit] members of its own, each in one of
/// the roles the ADR names (review 144 R144-7: the limit was 15 on paper,
/// 24 in the code, and nothing counted them). A new one is listed here
/// and in the ADR, with its role, or goes to the Reader, Service or
/// Commands it belongs to.
const _limit = 25;

const _direct = {
  // The book's life: kept, checked against the day, put in place, let go.
  'dispose', 'resetTo', 'checkDay', 'settled', 'keptAll', 'dataSource',
  // What changed, for the screens and the services' cache.
  'revision', 'revisionOf', 'watch', 'notifyListeners', 'remember',
  // The shared words of point 7.
  'today', 'newId', 'account', 'category', 'holding', 'loanOf',
  // State the screens share that no repository owns.
  'problem', 'amounts', 'billing', 'transferDrafts',
  // Reads of the book's whole state with the clock or the review index,
  // and the index worked out between frames (review 148 R148-2).
  'trashDaysLeft', 'recordsNeedingReview', 'recordsMovedAside',
  'prepareReview',
};

void main() {
  test('the scanner names each kind of member', () {
    expect(
      membersOf('''
final class Ledger extends ChangeNotifier {
  Ledger({
    required DateTime today,
  }) : _day = today;

  /// A doc.
  @override
  void dispose() {
    super.dispose();
  }
  DateTime get today => _clock();
  final DateTime Function() _clock;
  int trashDaysLeft(Trashed trashed) => _trashClock.daysLeft(trashed.since);
  final LedgerDataSource? dataSource;
  final problem = ValueNotifier<LedgerProblem?>(null);
  AccountReader get accounts => _accounts;
  T remember<T>(Object key, T Function() make, {required Set<Topic> reads}) =>
      _cache.get(key, make, reads);
  Future<bool> keptAll() async {
    return true;
  }
  List<review.NeedsReview> recordsNeedingReview() => _review.records;
  late final BudgetSpending budgetSpending = LedgerBudgetSpending(
    this,
  );
  late final balanceService = BalanceService(this);
  late final entryCommands = EntryCommands(this);
  late final entryValidator = EntryValidator(this);
}

final class _Other {
  void notCounted() {}
}
'''),
      [
        'dispose',
        'today',
        'trashDaysLeft',
        'dataSource',
        'problem',
        'remember',
        'keptAll',
        'recordsNeedingReview',
      ],
    );
  });

  test('Ledger keeps no more members of its own than ADR-0008 allows', () {
    final members = membersOf(
      File('lib/src/core/ledger/ledger.dart').readAsStringSync(),
    );
    expect(members.toSet(), _direct, reason: 'listed in ADR-0008 point 6');
    expect(members, hasLength(lessThanOrEqualTo(_limit)));
    expect(_direct, hasLength(_limit), reason: 'the limit is the list');
    final adr = File('../../docs/adr/0008-ledger-aggregates.md')
        .readAsStringSync();
    expect(adr, contains('不超過 $_limit 個'));
    for (final name in _direct) {
      expect(adr, contains('`$name`'), reason: 'ADR-0008 names $name');
    }
  });
}

/// The public members `class Ledger` declares itself in [source], in
/// order: its Readers (a getter of a `…Reader`), Services (`…Service`,
/// `…Validator`, `…Spending`) and Commands (`…Commands`) left out, as is
/// the constructor. A declaration is a line indented by two in the class.
List<String> membersOf(String source) {
  final lines = source.split('\n');
  final start = lines.indexWhere((l) => l.contains('class Ledger '));
  final found = <String>[];
  for (final line in lines.skip(start + 1)) {
    if (line == '}') break;
    if (!line.startsWith('  ') || line.startsWith('   ')) continue;
    final decl = line.trim();
    if (RegExp(r'^[/@})\]:]').hasMatch(decl)) continue;
    final name = _nameOf(decl);
    if (name == null || name.startsWith('_') || name == 'Ledger') continue;
    if (RegExp(r'Reader\??\s+get\s').hasMatch(decl)) continue;
    if (RegExp(r'(Service|Validator|Spending|Commands)$').hasMatch(name)) {
      continue;
    }
    found.add(name);
  }
  return found;
}

String? _nameOf(String decl) {
  final getter = RegExp(r'\bget\s+(\w+)').firstMatch(decl);
  if (getter != null) return getter[1];
  // A field with no value given: its name last (`Function()` in its type).
  if (decl.endsWith(';') && !decl.contains('=')) {
    return RegExp(r'(\w+)\s*;$').firstMatch(decl)?[1];
  }
  final assign = RegExp(r'(\w+)\s*=(?!>)').firstMatch(decl);
  final call = RegExp(r'(\w+)\s*(?:<[^>()]*>)?\s*\(').firstMatch(decl);
  final first = [?assign, ?call]..sort((a, b) => a.start.compareTo(b.start));
  return first.isEmpty ? null : first.first[1];
}
