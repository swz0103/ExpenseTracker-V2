import '../../../core/formatting/json_fields.dart';
import '../../../core/platform/saved_state.dart';

/// The part of [UpdateSettings] to follow.
enum UpdateTopic {
  /// Whether the app looks for a newer version by itself.
  updates,

  /// The version put off or passed over: the background job says nothing
  /// of it either.
  putOff,

  /// Whether the app opens itself once an update is in.
  opening,
}

/// What the look for a newer version keeps, in a file of its own
/// (`StateFolder`): whether it looks by itself, when it last did, the
/// version put off or passed over, and whether it opens itself after one.
final class UpdateSettings extends SavedState<UpdateTopic> {
  /// Kept in memory only, as in the preview and most tests, until kept in
  /// its file (`StateFolder.keep`).
  UpdateSettings() : super(UpdateTopic.values);

  /// Its keys, as the one settings file of 0.22 had them.
  static const savedAs = StatePart(
    'updates',
    keys: [
      'updateChecks',
      'updateCheckedAt',
      'updateLaterUntil',
      'updateSkipped',
      'updateOpens',
    ],
  );

  @override
  StatePart get part => savedAs;

  @override
  void readPlain(JsonFields json) {
    _updateChecks = json.flag('updateChecks') ?? true;
    _updateCheckedAt = DateTime.tryParse(json.text('updateCheckedAt') ?? '');
    _updateLaterUntil = DateTime.tryParse(json.text('updateLaterUntil') ?? '');
    _updateSkipped = json.whole('updateSkipped');
    _updateOpens = json.flag('updateOpens');
  }

  @override
  Map<String, Object?> get plainFields => {
    'updateChecks': _updateChecks,
    'updateCheckedAt': _updateCheckedAt?.toUtc().toIso8601String(),
    'updateLaterUntil': _updateLaterUntil?.toUtc().toIso8601String(),
    'updateSkipped': _updateSkipped,
    'updateOpens': ?_updateOpens,
  };

  @override
  List<Object?> of(UpdateTopic topic) => switch (topic) {
    UpdateTopic.updates => [_updateChecks],
    UpdateTopic.putOff => [_updateLaterUntil, _updateSkipped],
    UpdateTopic.opening => [_updateOpens],
  };

  /// Whether the app looks for a newer version by itself, at most daily.
  bool get updateChecks => _updateChecks;
  var _updateChecks = true;

  /// When it last looked.
  DateTime? get updateCheckedAt => _updateCheckedAt;
  DateTime? _updateCheckedAt;

  /// Notes that the app looked for a newer version at [at]. Tells no one.
  void updateChecked(DateTime at) => change(() => _updateCheckedAt = at);

  /// Until when a newer version waits to be offered again: 晚一點再說
  /// puts it off to the next day.
  DateTime? get updateLaterUntil => _updateLaterUntil;
  DateTime? _updateLaterUntil;

  /// The build 略過這一版 passed over: offered again only when a newer
  /// one comes.
  int? get updateSkipped => _updateSkipped;
  int? _updateSkipped;

  /// Puts off offering a newer version until [until], or passes over
  /// [skip]; 設定 › 關於 offers it whatever these say.
  void updateLater({DateTime? until, int? skip}) => change(() {
    _updateLaterUntil = until ?? _updateLaterUntil;
    _updateSkipped = skip ?? _updateSkipped;
  });

  /// 更新後自動打開, as chosen; null while never touched. What the phone
  /// allows counts as well (`UpdateOpening.on`).
  bool? get updateOpens => _updateOpens;
  bool? _updateOpens;

  void update({bool? updateChecks, bool? updateOpens}) => change(() {
    _updateChecks = updateChecks ?? _updateChecks;
    _updateOpens = updateOpens ?? _updateOpens;
  });
}
