import 'package:flutter/foundation.dart';

import '../formatting/json_fields.dart';
import 'state_files.dart';

/// One part of the saved choices, as its files keep it: their name in the
/// settings folder (`AppFiles.settings`) and the keys it keeps there.
///
/// Each key keeps the name it had in the one settings file of 0.22 and
/// before (`AppFiles.preferences`), so moving that file (`StateFolder`)
/// takes each key, its value as it was, to the part that lists it: the
/// map from the old file to the new ones is the parts' lists of keys.
final class StatePart {
  const StatePart(
    this.name, {
    required this.keys,
    this.privateKeys = const [],
    this.plainWhenUnsealed = const [],
    this.formerKeys = const [],
  });

  /// The files' name: `<name>.json`, and `<name>.sealed` for
  /// [privateKeys].
  final String name;

  /// The keys kept plain.
  final List<String> keys;

  /// The keys that could say who the person is, sealed with the phone's
  /// Keystore.
  final List<String> privateKeys;

  /// Of [privateKeys], those that say nothing of the person by themselves
  /// (a random salt): kept in the plain file when the Keystore will not
  /// seal, so they stay the same from one start to the next. The others
  /// are then kept in memory only, never written plain.
  final List<String> plainWhenUnsealed;

  /// Keys an older version kept, read and no longer written (震動's on or
  /// off before 0.20.0).
  final List<String> formerKeys;

  /// Every key of the old file this part takes.
  List<String> get every => [...keys, ...privateKeys, ...formerKeys];
}

/// The choices one feature keeps, in files of its own (`StateFolder`), or
/// in memory only, as in the preview and most tests.
///
/// Not a [Listenable] as a whole: a page follows the parts it reads
/// ([watch]). Each change is written a moment later, off the UI thread,
/// changes close together in one write ([saved]).
abstract base class SavedState<T extends Enum> {
  SavedState(List<T> topics)
    : _topics = {for (final topic in topics) topic: _Topic()};

  /// Its files' name and keys.
  StatePart get part;

  /// Where it is kept; null in memory only.
  StateFiles? _files;

  // ---- what each part says of itself ----

  /// Reads the plain fields of [json], each on its own: one that cannot be
  /// read keeps its default and costs none of the others.
  @protected
  void readPlain(JsonFields json);

  /// Reads the private fields of [json]; true when it had any.
  @protected
  bool readPrivate(JsonFields json) => false;

  /// The fields kept plain.
  @protected
  Map<String, Object?> get plainFields;

  /// The fields kept sealed.
  @protected
  Map<String, Object?> get privateFields => const {};

  /// Nothing private is kept: no sealed part is needed.
  @protected
  bool get noPrivate => true;

  /// Something private was chosen (or cleared) by the person since the
  /// start: a sealed part that did not open is then written over.
  @protected
  bool privateChosen = false;

  /// Done once read: true when what was read is to be written again.
  @protected
  bool afterRead() => false;

  /// What [topic] holds, to tell whether a change touched it.
  @protected
  List<Object?> of(T topic);

  // ---- following ----

  final Map<T, _Topic> _topics;

  /// Tells of a change to any of [topics] (none of the others): what a
  /// page or a job reads, and nothing more.
  Listenable watch(Set<T> topics) {
    assert(topics.isNotEmpty, 'Watch the topics read.');
    return Listenable.merge([for (final topic in topics) _topics[topic]]);
  }

  /// Makes [change], tells the topics it changed, and keeps it.
  @protected
  void change(void Function() change) {
    final before = {for (final topic in _topics.keys) topic: of(topic)};
    change();
    for (final MapEntry(key: topic, value: told) in _topics.entries) {
      if (!listEquals(before[topic], of(topic))) told.tell();
    }
    _files?.save();
  }

  // ---- keeping ----

  /// Its sealed part did not open (the Keystore refused it) and nothing
  /// private was chosen since: a private field read as unset may be set.
  bool get privateUnread => _files?.sealedUnread ?? false;

  /// Done once every change so far is written (or could not be): before
  /// the app is left, so the background jobs read what was chosen.
  Future<void> get saved => _files?.saved ?? Future<void>.value();

  /// What the files keep of it now.
  KeptState _kept() => KeptState(
    plain: plainFields,
    private: privateFields,
    noPrivate: noPrivate,
    privateChosen: privateChosen,
  );

  /// Reads it from the files of [folder], `StateFolder`'s, and keeps it
  /// there from now on: true when what was read was written again.
  Future<bool> keepIn(StateFiles Function(KeptState Function()) folder) async {
    final files = _files = folder(_kept);
    var again = false;
    final read = await files.read(
      plain: (json) {
        readPlain(json);
        // An older version kept these in the plain file: sealed now.
        again = readPrivate(json);
      },
      sealed: readPrivate,
    );
    if (afterRead()) again = true;
    await files.clearHalfWritten();
    if (!read) return false;
    if (again || files.sealedElsewhere) {
      files.save();
      return true;
    }
    return false;
  }

  /// Reads [plain] and [private] and keeps them in memory only: a move of
  /// the old file that could not be finished (`StateFolder`).
  void keepInMemory(JsonFields plain, JsonFields private) {
    readPlain(plain);
    readPrivate(plain);
    readPrivate(private);
    afterRead();
  }
}

/// One part of a [SavedState] to follow.
final class _Topic extends ChangeNotifier {
  void tell() => notifyListeners();
}
