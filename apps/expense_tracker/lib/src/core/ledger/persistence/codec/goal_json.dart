import '../../models/models.dart';
import 'field_reads.dart';

/// A savings goal as its row keeps it: what is not set is left out.
Map<String, Object?> goalToJson(Goal g) => {
  'id': g.id,
  'name': g.name,
  'icon': g.icon,
  'color': g.color,
  'target': g.target,
  'since': dayText(g.since),
  if (g.due case final due?) 'due': dayText(due),
  if (g.opening != 0) 'opening': g.opening,
  if (g.puts.isNotEmpty)
    'puts': [
      for (final p in g.puts) {'on': dayText(p.on), 'amount': p.amount},
    ],
  if (g.closedOn case final day?) 'closedOn': dayText(day),
};

Goal goalFromJson(Map<String, Object?> json) => readRecord(() {
  DateTime? day(String key) => switch (json[key]) {
    null => null,
    final value => dateOf(wordsOf(value)),
  };
  return Goal(
    id: needWords(json, 'id'),
    name: needWords(json, 'name'),
    icon: needWords(json, 'icon'),
    color: intOf(json['color']),
    target: intOf(json['target']),
    since: day('since')!,
    due: day('due'),
    opening: intOrNone(json['opening']) ?? 0,
    puts: switch (json['puts']) {
      final List<Object?> puts => [
        for (final put in puts.cast<Map<String, Object?>>())
          GoalPut(dateOf(wordsOf(put['on'])), intOf(put['amount'])),
      ],
      _ => const [],
    },
    closedOn: day('closedOn'),
  );
});
