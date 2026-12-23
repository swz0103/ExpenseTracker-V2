import '../../../core/formatting/json_fields.dart';
import '../../../core/platform/saved_state.dart';

/// The part of [CaptureSettings] to follow.
enum CaptureTopic {
  /// Whether the sure ones are booked by themselves.
  booking,
}

/// Whether purchases heard of are booked by themselves where nothing is
/// left to ask (刷卡自動入帳), kept on this phone in a file of its own
/// (`StateFolder`), as whether they are heard of at all is this phone's.
/// Off until the person turns it on.
final class CaptureSettings extends SavedState<CaptureTopic> {
  /// Kept in memory only, as in the preview and most tests, until kept in
  /// its file (`StateFolder.keep`).
  CaptureSettings() : super(CaptureTopic.values);

  static const savedAs = StatePart('captures', keys: ['bookSure']);

  var _bookSure = false;

  @override
  StatePart get part => savedAs;

  @override
  void readPlain(JsonFields json) => _bookSure = json.flag('bookSure') ?? false;

  @override
  Map<String, Object?> get plainFields => {'bookSure': _bookSure};

  @override
  List<Object?> of(CaptureTopic topic) => switch (topic) {
    CaptureTopic.booking => [_bookSure],
  };

  /// Whether the sure ones are booked by themselves.
  bool get bookSure => _bookSure;

  void update({required bool bookSure}) => change(() => _bookSure = bookSure);
}
