/// Rule C3: the characterization baseline under
/// apps/expense_tracker/test/baseline/ is only changed on purpose. A pull
/// request that modifies or deletes an existing baseline file must say why in
/// a commit message with a `Baseline-Change: <reason>` line; adding new
/// baseline files needs nothing.
library;

import 'dart:convert';

const baselineDirectory = 'apps/expense_tracker/test/baseline/';

/// The baseline files that [nameStatus] (the output of
/// `git diff --no-renames --name-status`) modifies, deletes or retypes.
/// Added files are fine. Paths may be quoted by git when they hold unusual
/// characters; the quotes are stripped.
List<String> changedBaselineFiles(String nameStatus) {
  final changed = <String>[];
  for (final line in nameStatus.split('\n')) {
    final parts = line.trimRight().split('\t');
    if (parts.length < 2) continue;
    final status = parts.first;
    if (status.isEmpty || status.startsWith('A')) continue;
    // Without --no-renames or copy detection, every path involved counts:
    // a renamed-away baseline file is a deleted one.
    final paths = status.startsWith('C') ? [parts[1]] : parts.sublist(1);
    for (final path in paths) {
      final clean = path.length >= 2 && path.startsWith('"')
          ? path.substring(1, path.length - 1)
          : path;
      if (clean.startsWith(baselineDirectory)) changed.add(clean);
    }
  }
  return changed;
}

final _reason = RegExp(r'^Baseline-Change:[ \t]*\S', multiLine: true);

/// Whether any commit message in [log] (`git log --format=%B`) carries a
/// `Baseline-Change: <reason>` line with a non-empty reason.
bool hasBaselineReason(String log) => _reason.hasMatch(log);

/// The lists that only shrink and the floors that only rise: each may be
/// loosened by `--update --allow-growth` (or by hand) in the same pull
/// request that needs it, so the pull request is held to its base's copy.
/// Loosening one needs the same `Baseline-Change: <reason>` line;
/// tightening needs nothing.
const ratchetFiles = {
  'tooling/rules/baseline.json': RatchetKind.counts,
  'tooling/coverage_floors.json': RatchetKind.floors,
  'tooling/mutation/baseline.json': RatchetKind.floors,
  'tooling/architecture_checks/uncovered.txt': RatchetKind.lines,
};

/// How a ratchet file is read: counts of findings by rule and file, which
/// may only fall; floors by name, which may only rise; or lines, of which
/// none may be added.
enum RatchetKind { counts, floors, lines }

/// What [after] loosens of [before], both the text of a ratchet file of
/// [kind]; empty when it only tightens or keeps it. [before] is null for
/// a file the base does not have, which loosens nothing.
List<String> loosened(RatchetKind kind, String? before, String after) {
  if (before == null) return const [];
  Map<String, dynamic> read(String text) =>
      text.trim().isEmpty ? const {} : jsonDecode(text) as Map<String, dynamic>;
  switch (kind) {
    case RatchetKind.counts:
      final was = read(before);
      final now = read(after);
      return [
        for (final MapEntry(key: rule, value: files) in now.entries)
          for (final MapEntry(key: file, value: count)
              in (files as Map<String, dynamic>).entries)
            if ((count as num) >
                ((was[rule] as Map<String, dynamic>?)?[file] as num? ?? 0))
              '$rule $file: '
                  '${(was[rule] as Map<String, dynamic>?)?[file] ?? 0} -> $count',
      ];
    case RatchetKind.floors:
      final was = read(before);
      final now = read(after);
      return [
        for (final MapEntry(:key, :value) in was.entries)
          if (!now.containsKey(key))
            '$key: $value -> gone'
          else if ((now[key] as num) < (value as num))
            '$key: $value -> ${now[key]}',
      ];
    case RatchetKind.lines:
      List<String> kept(String text) => [
        for (final line in const LineSplitter().convert(text))
          if (line.trim().isNotEmpty && !line.startsWith('#')) line.trim(),
      ];
      final was = kept(before).toSet();
      return [
        for (final line in kept(after))
          if (!was.contains(line)) '+ $line',
      ];
  }
}
