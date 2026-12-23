import '../models/models.dart';

/// What the screens may ask of the purchases read from outside the book
/// (自動帶入).
abstract interface class CaptureReader {
  /// Every capture, in the order heard, those done with too; the list
  /// cannot be changed.
  List<Capture> get all;

  /// Those the person has yet to book or leave out, the latest spent
  /// first.
  List<Capture> get waiting;

  /// Those booked or left out, the latest spent first.
  List<Capture> get done;

  /// The capture [id]; null when the book has none.
  Capture? byId(String id);

  /// The capture the entry [id] was booked from; null when it was not
  /// from one.
  Capture? ofEntry(String id);
}

/// The purchases read from outside the book. The commands that write use
/// it; the screens see a [CaptureReader].
final class CaptureRepository implements CaptureReader {
  CaptureRepository([Iterable<Capture> captures = const []])
    : _items = {for (final c in captures) c.id: c};

  /// By id, in the order heard.
  final Map<String, Capture> _items;

  @override
  List<Capture> get all => List.unmodifiable(_items.values);

  @override
  List<Capture> get waiting => _latest(waiting: true);

  @override
  List<Capture> get done => _latest(waiting: false);

  List<Capture> _latest({required bool waiting}) {
    final found = [
      for (final c in _items.values)
        if ((c.state == CaptureState.waiting) == waiting) c,
    ];
    found.sort((a, b) {
      final byTime = b.at.compareTo(a.at);
      return byTime != 0 ? byTime : a.id.compareTo(b.id);
    });
    return List.unmodifiable(found);
  }

  @override
  Capture? byId(String id) => _items[id];

  @override
  Capture? ofEntry(String id) => id.startsWith(Capture.entryPrefix)
      ? _items[id.substring(Capture.entryPrefix.length)]
      : null;

  /// Puts [capture] in place of the one of its id, where that stood; last
  /// for a new one.
  void put(Capture capture) => _items[capture.id] = capture;

  /// Takes the captures of [captures], as when the book is read again.
  void replaceWith(Iterable<Capture> captures) {
    final copy = [...captures];
    _items
      ..clear()
      ..addAll({for (final c in copy) c.id: c});
  }
}
