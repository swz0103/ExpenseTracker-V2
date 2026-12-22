import 'package:core/foundation_values.dart' show YearMonth;
import 'package:ledger_entries/model.dart';

/// A category as the cards draw it: the key of its `icon` and its
/// `color` (ARGB).
typedef RecapCategory = ({String icon, int color});

/// A savings goal as it stood at the end of the month looked back on.
final class RecapGoal {
  const RecapGoal({
    required this.name,
    required this.icon,
    required this.color,
    required this.target,
    required this.saved,
    required this.percent,
    required this.put,
    this.monthly,
    this.late = false,
  });

  final String name;

  /// The key of its icon, and its colour (ARGB).
  final String icon;
  final int color;

  final int target;
  final int saved;

  /// How much of the target it held, in whole percent, rounded down: 100
  /// only once it is all there.
  final int percent;

  /// What was put in over the month, less what was taken out.
  final int put;

  /// What each month after needs to come to the target in time; null with
  /// no month due, or once it is over.
  final int? monthly;

  /// Its month is over and it is not there.
  final bool late;

  int get left => saved >= target ? 0 : target - saved;

  /// How many months more it takes at what was put in over the month,
  /// rounded up; null when it is there, or nothing was put in.
  int? get monthsMore => left == 0 || put <= 0 ? null : (left + put - 1) ~/ put;
}

/// What 月結回顧 reads of the book. The day and whether amounts are
/// hidden are the page's `BookView`'s. The app answers it over its ledger
/// (`app/ledger_recap.dart`).
abstract interface class RecapReads {
  /// The entries dated in the month of [year] and [month].
  List<Entry> inMonth(int year, int month);

  /// The category the category [name] sits under; null at the top.
  String? parentOf(String name);

  /// How the category [name] is drawn.
  RecapCategory category(String name);

  /// The savings goals under way as [month] ended, the one due first at
  /// the top.
  List<RecapGoal> goalsBy(YearMonth month);
}
