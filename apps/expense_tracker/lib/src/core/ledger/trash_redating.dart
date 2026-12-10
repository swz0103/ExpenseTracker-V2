import 'persistence/ledger_data_source.dart';
import 'repositories/trash_repository.dart';
import 'trash_clock.dart';

/// Keeps those entries of [trash] deleted since the trash lost time, or
/// by a clock it did not believe, as deleted on the day it believed after
/// a jump ([TrashClock.lift]), and has the change kept through [keep].
/// The lift is noted made only once they are kept ([whenKept]): a book
/// closed between the two lifts them again, and never lets them go early
/// (review 130 #8). An entry is only ever moved later, never back
/// (review 130 #2).
void redateTrash(
  TrashClock clock,
  TrashRepository trash, {
  required void Function(WriteBatch batch) keep,
  required void Function(void Function() done) whenKept,
}) {
  final lift = clock.lift;
  if (lift == null) return;
  final moved = trash.redate(lift.to, from: lift.from);
  if (moved.isNotEmpty) keep(WriteBatch(trash: moved));
  whenKept(() => clock.lifted(lift));
}
