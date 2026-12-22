import '../../../core/formatting/json_fields.dart';
import '../../../core/platform/preference_choices.dart';
import '../../../core/platform/saved_state.dart';

/// The parts of [OverviewSettings] that can be followed on their own.
enum OverviewTopic {
  /// 總覽's blocks.
  overview,

  /// What the home-screen widget shows, and that its way was shown.
  homeWidget,

  /// The reminder that no backup is on was closed.
  backupNudge,

  /// 隱藏金額 is on.
  amountsHidden,

  /// The first steps on a new book were closed.
  startSteps,

  /// The card 開始使用 was closed.
  startCard,

  /// The last month whose 回顧 was put away.
  recap,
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
    keys: [
      'overview',
      'widgetFigures',
      'widgetShown',
      'backupNudgeClosed',
      'amountsHidden',
      'startStepsClosed',
      'startCardClosed',
      'recapClosed',
    ],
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
    _backupNudgeClosed = json.flag('backupNudgeClosed') ?? false;
    _amountsHidden = json.flag('amountsHidden') ?? false;
    _startStepsClosed = json.flag('startStepsClosed') ?? false;
    _startCardClosed = json.flag('startCardClosed') ?? false;
    _recapClosed = json.text('recapClosed');
  }

  @override
  Map<String, Object?> get plainFields => {
    'overview': _overview,
    'widgetFigures': _widgetFigures.name,
    'widgetShown': _widgetShown,
    'backupNudgeClosed': _backupNudgeClosed,
    'amountsHidden': _amountsHidden,
    'startStepsClosed': _startStepsClosed,
    'startCardClosed': _startCardClosed,
    'recapClosed': _recapClosed,
  };

  @override
  List<Object?> of(OverviewTopic topic) => switch (topic) {
    OverviewTopic.overview => [_overview == null, ...?_overview],
    OverviewTopic.homeWidget => [_widgetFigures, _widgetShown],
    OverviewTopic.backupNudge => [_backupNudgeClosed],
    OverviewTopic.amountsHidden => [_amountsHidden],
    OverviewTopic.startSteps => [_startStepsClosed],
    OverviewTopic.startCard => [_startCardClosed],
    OverviewTopic.recap => [_recapClosed],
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

  /// 總覽's reminder that no backup is on was closed for good (UX-02).
  bool get backupNudgeClosed => _backupNudgeClosed;
  var _backupNudgeClosed = false;

  /// 隱藏金額 was on when last changed (SEC-03): the next start opens with
  /// amounts as dots, and writes none to the notifications or the widget.
  bool get amountsHidden => _amountsHidden;
  var _amountsHidden = false;

  /// 總覽's first steps on a new book were closed for good (UX-12).
  bool get startStepsClosed => _startStepsClosed;
  var _startStepsClosed = false;

  /// The card 開始使用 at the foot of 首頁 was closed for good (N2). Only
  /// that is kept: what of it is done is read off the book and the backup
  /// settings each time (`startItems`).
  bool get startCardClosed => _startCardClosed;
  var _startCardClosed = false;

  /// The month, as `2026-09`, whose 月結回顧 was put away with its cross on
  /// 首頁; null while none was. The next month's comes up again.
  String? get recapClosed => _recapClosed;
  String? _recapClosed;

  void update({
    WidgetFigures? widgetFigures,
    bool? widgetShown,
    bool? backupNudgeClosed,
    bool? amountsHidden,
    bool? startStepsClosed,
    bool? startCardClosed,
    String? recapClosed,
  }) => change(() {
    _widgetFigures = widgetFigures ?? _widgetFigures;
    _widgetShown = widgetShown ?? _widgetShown;
    _backupNudgeClosed = backupNudgeClosed ?? _backupNudgeClosed;
    _amountsHidden = amountsHidden ?? _amountsHidden;
    _startStepsClosed = startStepsClosed ?? _startStepsClosed;
    _startCardClosed = startCardClosed ?? _startCardClosed;
    _recapClosed = recapClosed ?? _recapClosed;
  });
}
