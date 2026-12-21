import '../ledger/models/broker_settings.dart';

import '../formatting/json_fields.dart';
import 'preference_choices.dart';
import 'saved_state.dart';

/// The parts of [Preferences] that can be followed on their own
/// ([SavedState.watch]).
enum PreferenceTopic {
  /// [Preferences.appearance], [Preferences.highContrast],
  /// [Preferences.vibration].
  look,

  /// [Preferences.started], the first-start tour.
  start,
}

/// What the whole app keeps of the person's choices, whichever page is
/// open: its colours and the taps felt, the first-start tour seen, and
/// the phone's copy of the book's broker terms. Each feature keeps its
/// own beside it (`StateFolder`); this is the part no one feature owns.
final class Preferences extends SavedState<PreferenceTopic> {
  /// Kept in memory only, as in the preview and most tests, until kept in
  /// its files (`StateFolder.keep`).
  Preferences() : super(PreferenceTopic.values);

  /// Its keys, as the one settings file of 0.22 had them.
  static const savedAs = StatePart(
    'app',
    keys: [
      'appearance',
      'highContrast',
      'vibration',
      'started',
      'brokerDiscount',
      'minimumFee',
      'oddLotMinimumFee',
      'brokerFromBook',
    ],
    formerKeys: ['haptics'],
  );

  @override
  StatePart get part => savedAs;

  @override
  void readPlain(JsonFields json) {
    _appearance = Appearance.values.firstWhere(
      (a) => a.name == json.text('appearance'),
      orElse: () => Appearance.system,
    );
    _highContrast = json.flag('highContrast') ?? false;
    // Before 0.20.0 only on or off was kept: on is 標準.
    _vibration = Vibration.values.firstWhere(
      (v) => v.name == json.text('vibration'),
      orElse: () =>
          json.flag('haptics') == false ? Vibration.off : Vibration.standard,
    );
    _started = json.flag('started') ?? false;
    final discount = json.whole('brokerDiscount');
    final minimumFee = json.whole('minimumFee');
    final oddLotFee = json.whole('oddLotMinimumFee');
    _brokerFromBook = json.flag('brokerFromBook') ?? false;
    _phoneBroker = discount == null && minimumFee == null && oddLotFee == null
        ? null
        : BrokerSettings.standard.copyWith(
            discount: discount,
            minimumFee: minimumFee,
            oddLotFee: oddLotFee,
          );
  }

  @override
  Map<String, Object?> get plainFields => {
    'appearance': _appearance.name,
    'highContrast': _highContrast,
    'vibration': _vibration.name,
    'started': _started,
    'brokerDiscount': ?_phoneBroker?.discount,
    'minimumFee': ?_phoneBroker?.minimums.boardLot,
    'oddLotMinimumFee': ?_phoneBroker?.minimums.oddLot,
    'brokerFromBook': _brokerFromBook,
  };

  @override
  List<Object?> of(PreferenceTopic topic) => switch (topic) {
    PreferenceTopic.look => [_appearance, _highContrast, _vibration],
    PreferenceTopic.start => [_started],
  };

  // ---- the settings ----

  Appearance get appearance => _appearance;
  var _appearance = Appearance.system;

  /// 高對比: grey words deeper and lines clearer, light or dark.
  bool get highContrast => _highContrast;
  var _highContrast = false;

  /// 震動: a tick on choices, a tap on saving, and how heavy.
  Vibration get vibration => _vibration;
  var _vibration = Vibration.standard;

  /// The first-start tour has been seen or skipped.
  bool get started => _started;
  var _started = false;

  /// The broker's terms in an earlier version's keys, never cleared, and
  /// whether [keepBrokerFromBook] put them, until an older app rewrites.
  BrokerSettings? get phoneBroker => _phoneBroker;
  BrokerSettings? _phoneBroker;
  bool get brokerFromBook => _brokerFromBook;
  var _brokerFromBook = false;
  void keepBrokerFromBook(BrokerSettings broker) {
    if (_brokerFromBook && _phoneBroker == broker) return;
    _brokerFromBook = true;
    change(() => _phoneBroker = broker);
  }

  void update({
    Appearance? appearance,
    bool? highContrast,
    Vibration? vibration,
    bool? started,
  }) => change(() {
    _appearance = appearance ?? _appearance;
    _highContrast = highContrast ?? _highContrast;
    _vibration = vibration ?? _vibration;
    _started = started ?? _started;
  });
}
