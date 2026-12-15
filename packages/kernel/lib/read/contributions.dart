import '../model/day.dart';
import '../model/ids.dart';
import 'book_reader.dart';

/// A named place owners add things to and the app reads from; the type
/// is the contract every contribution meets. Anyone may declare one: the
/// journal declares [valuers], a screen package may declare its blocks.
///
/// With [keyOf], no two items of the point may share a key: a module
/// installed twice, or two owners naming one backup section, is refused
/// when added ([DuplicateContribution]) instead of counted twice. With
/// [orderOf], [Contributions.sorted] reads the point by that order.
final class ContributionPoint<T> {
  const ContributionPoint(this.name, {this.keyOf, this.orderOf});
  final String name;

  /// What no two items of the point may share; null when any may.
  final Object? Function(T item)? keyOf;

  /// Where an item stands in [Contributions.sorted], lowest first.
  final int Function(T item)? orderOf;
}

/// An item added to a point that already holds one with its key: a
/// mistake of the code that installs the modules, found when the app
/// starts (`installModules`), never a person's.
final class DuplicateContribution extends Error {
  DuplicateContribution(this.point, this.key, this.first, this.second);

  final String point;
  final Object key;

  /// Who added the item kept, and who tried to add another.
  final OwnerId first;
  final OwnerId second;

  @override
  // Exception to error data: the names of a point, a key and modules, all
  // of the code (a mistake in installing the modules).
  String toString() =>
      'DuplicateContribution: $second adds "$key" to $point, which '
      '$first already added';
}

/// Every contribution, by point.
final class Contributions {
  final _items = <ContributionPoint<Object?>, List<(OwnerId, Object?)>>{};

  /// Where an owner adds to [point]: `on(point).add(owner, item)`. Two
  /// steps on purpose: as one generic call, Dart widens the type until a
  /// wrongly shaped item fits, and the mistake shows only when the point
  /// is read. Here the point fixes the type before the item is seen.
  ContributionSlot<T> on<T>(ContributionPoint<T> point) =>
      ContributionSlot._(point, _items[point] ??= []);

  /// What was added to [point], in the order added.
  List<T> of<T>(ContributionPoint<T> point) => [
    for (final (_, item) in _items[point] ?? const <(OwnerId, Object?)>[])
      item as T,
  ];

  /// What was added to [point], with who added it, in the order added.
  List<(OwnerId, T)> owned<T>(ContributionPoint<T> point) => [
    for (final (owner, item) in _items[point] ?? const <(OwnerId, Object?)>[])
      (owner, item as T),
  ];

  /// What was added to [point] in its order ([ContributionPoint.orderOf]),
  /// a tie broken by the owner's name and then by the order added, so
  /// the order the modules are installed in never decides it. A point
  /// with no order is read in the order added.
  List<T> sorted<T>(ContributionPoint<T> point) {
    final orderOf = point.orderOf;
    final items = [
      for (final (i, (owner, item)) in owned(point).indexed) (i, owner, item),
    ];
    if (orderOf != null) {
      items.sort((a, b) {
        final byOrder = orderOf(a.$3).compareTo(orderOf(b.$3));
        if (byOrder != 0) return byOrder;
        final byOwner = a.$2.value.compareTo(b.$2.value);
        return byOwner != 0 ? byOwner : a.$1.compareTo(b.$1);
      });
    }
    return [for (final (_, _, item) in items) item];
  }
}

/// The place of one point items are added to.
final class ContributionSlot<T> {
  ContributionSlot._(this._point, this._items);
  final ContributionPoint<T> _point;
  final List<(OwnerId, Object?)> _items;

  /// Adds [item] from [owner]; refused with [DuplicateContribution] when
  /// the point keys its items and one with the same key is there.
  void add(OwnerId owner, T item) {
    final keyOf = _point.keyOf;
    if (keyOf != null) {
      final key = keyOf(item);
      for (final (first, kept) in _items) {
        if (key != null && keyOf(kept as T) == key) {
          // Exception to error data: names of the code (see the class).
          throw DuplicateContribution(_point.name, key, first, owner);
        }
      }
    }
    _items.add((owner, item));
  }
}

/// What [amount] of [unit] (a currency's minor units, or a quantity of a
/// commodity) is worth in the book's own currency at the end of [asOf];
/// null when this valuer does not know the unit.
typedef Valuer = int? Function(String unit, BigInt amount, Day asOf);

/// Where prices and rates come in, for net worth.
const valuers = ContributionPoint<Valuer>('valuers');

/// What the app gives a module as it installs it, besides the points
/// (review 46, 10): the journal's [reader] (asked when needed, as the
/// claims it reads by are being installed), a [setting] by key, and the
/// app's [valuer] of stocks and currencies, which `installModules` adds
/// to [valuers]. Installed for the screens alone, there is no reader and
/// nothing is valued.
final class ModuleHost {
  const ModuleHost({this.valuer, this.reader, this.setting = _none});

  final Valuer? valuer;
  final BookReader Function()? reader;
  final Object? Function(String key) setting;

  static Object? _none(String key) => null;
}
