// The check the plan snapshots share (journal_store_plans_test,
// encrypted_database_plans_test): which tables a query plan reads whole.

/// The tables of [large] [plan] reads whole, by the names [sql] gives
/// them. The planner names a table by its alias where [sql] gives it one
/// (`FROM posting p` scans as `SCAN p`), so each name a scan reads is
/// taken back to its table first; a name that is neither a table nor an
/// alias of [sql] counts as a whole read too, so that nothing it fails
/// to follow slips through (review 150 R150-1). Rows of a VALUES clause
/// and a subquery are not tables.
Set<String> wholeReads(String sql, String plan, {required List<String> large}) {
  final tables = <String, String>{};
  final named = RegExp(
    r'\b(?:FROM|JOIN)\s+(\w+)(?:\s+(?:AS\s+)?(\w+))?',
    caseSensitive: false,
  );
  for (final m in named.allMatches(sql)) {
    tables[m[1]!] = m[1]!;
    // A keyword after the table (WHERE, ORDER, ON…) is never a name a
    // plan scans, so taking it for an alias does no harm.
    if (m[2] case final alias?) tables.putIfAbsent(alias, () => m[1]!);
  }
  final whole = <String>{};
  for (final m in RegExp(r'\bSCAN ([A-Za-z_]\w*)').allMatches(plan)) {
    final name = m[1]!;
    if (name == 'CONSTANT') continue; // SCAN CONSTANT ROW: no table
    final table = tables[name];
    if (table == null || large.contains(table)) whole.add(table ?? name);
  }
  return whole;
}
