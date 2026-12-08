import '../../../core/formatting/json_fields.dart';
import '../../../core/platform/preference_choices.dart';
import '../../../core/platform/saved_state.dart';

/// The parts of [OverviewSettings] that can be followed on their own.
enum OverviewTopic {
  /// 總覽's blocks.
  overview,

  /// What the home-screen widget shows, and that its way was shown.
  homeWidget,
}

/// What 總覽 and the home-screen widget keep of the person's choices, in
/// a file of their own (`StateFolder`): 總覽's blocks, and what the
/// widget shows.
final class OverviewSettings extends SavedState<OverviewTopic> {
  /// Kept in memory only, as in the preview and most tests, until kept in
  /// its file (`StateFolder.keep`).
  OverviewSettings() : super(OverviewTopic.values);

  /// Its keys, as the one settings file of 0.22 had them.
  static const savedAs = StatePart(
    'overview',
    keys: ['overview', 'widgetFigures', 'widgetShown'],
  );

  @override
  StatePart get part => savedAs;

  @override
  void readPlain(JsonFields json) {
    _overview = json.texts('overview');
    _widgetFigures = WidgetFigures.values.firstWhere(
      (f) => f.name == json.text('widgetFigures'),
      orElse: () => WidgetFigures.off,
    );
    _widgetShown = json.flag('widgetShown') ?? false;
  }

  @override
  Map<String, Object?> get plainFields => {
    'overview': _overview,
    'widgetFigures': _widgetFigures.name,
    'widgetShown': _widgetShown,
  };

  @override
  List<Object?> of(OverviewTopic topic) => switch (topic) {
    OverviewTopic.overview => [_overview == null, ...?_overview],
    OverviewTopic.homeWidget => [_widgetFigures, _widgetShown],
  };

  /// 總覽's blocks in the order chosen, a hidden one written `!name`;
  /// null for the order the app comes with.
  List<String>? get overview => _overview;
  List<String>? _overview;

  /// Keeps 總覽's blocks as [blocks], or the app's order with null.
  void overviewSet(List<String>? blocks) => change(() {
    _overview = blocks == null ? null : List.unmodifiable(blocks);
  });

  /// What the home-screen widget shows; nothing until chosen, as the
  /// home screen is seen by anyone holding the phone.
  WidgetFigures get widgetFigures => _widgetFigures;
  var _widgetFigures = WidgetFigures.off;

  /// The way to the home-screen widget was shown.
  bool get widgetShown => _widgetShown;
  var _widgetShown = false;

  void update({WidgetFigures? widgetFigures, bool? widgetShown}) => change(() {
    _widgetFigures = widgetFigures ?? _widgetFigures;
    _widgetShown = widgetShown ?? _widgetShown;
  });
}
