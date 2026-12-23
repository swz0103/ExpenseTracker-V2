import 'package:core/foundation_values.dart' show NameSalt;

import '../../../core/formatting/json_fields.dart';
import '../../../core/platform/saved_state.dart';

/// The part of [ReminderSettings] to follow.
enum ReminderTopic {
  /// The reminders and budget notifications chosen, and the nudge's time.
  reminders,
}

/// What the reminders keep of the person's choices, in files of their own
/// (`StateFolder`): which notifications come and when, and, sealed, the
/// budget notifications already posted and the salt their tags are made
/// under.
final class ReminderSettings extends SavedState<ReminderTopic> {
  /// Kept in memory only, as in the preview and most tests, until kept in
  /// its files (`StateFolder.keep`).
  ReminderSettings() : super(ReminderTopic.values);

  /// Its keys, as the one settings file of 0.22 had them.
  static const savedAs = StatePart(
    'reminders',
    keys: [
      'dueAlerts',
      'dailyNudge',
      'nudgeHour',
      'nudgeMinute',
      'exactReminders',
      'budgetAlerts',
    ],
    privateKeys: ['budgetAlerted', 'budgetTold', 'noticeSalt'],
    // Random, naming nothing: a notice's tag must stay the same at each
    // start, or the budgets' notices are taken away and posted anew.
    plainWhenUnsealed: ['noticeSalt'],
  );

  @override
  StatePart get part => savedAs;

  @override
  void readPlain(JsonFields json) {
    _dueAlerts = json.flag('dueAlerts') ?? false;
    _dailyNudge = json.flag('dailyNudge') ?? false;
    _nudgeHour = json.whole('nudgeHour') ?? defaultNudgeHour;
    _nudgeMinute = json.whole('nudgeMinute') ?? 0;
    _exactReminders = json.flag('exactReminders') ?? false;
    _budgetAlerts = json.flag('budgetAlerts') ?? false;
  }

  @override
  bool readPrivate(JsonFields json) {
    final had = privateFields.keys.any(json.json.containsKey);
    if (json.json.containsKey('budgetAlerted')) {
      _budgetAlerted = {...?json.texts('budgetAlerted')};
    }
    if (json.object('budgetTold') case final told?) {
      _budgetTold = {
        for (final key in told.json.keys)
          if (told.whole(key) case final at?)
            key: DateTime.fromMillisecondsSinceEpoch(at),
      };
    }
    // One damaged is made anew at its first use: notices showing are
    // cleared once.
    if (json.text('noticeSalt') case final salt?) {
      _noticeSalt = NameSalt.tryParse(salt);
    }
    return had;
  }

  @override
  Map<String, Object?> get plainFields => {
    'dueAlerts': _dueAlerts,
    'dailyNudge': _dailyNudge,
    'nudgeHour': _nudgeHour,
    'nudgeMinute': _nudgeMinute,
    'exactReminders': _exactReminders,
    'budgetAlerts': _budgetAlerts,
  };

  /// The fields that could say who the person is: never in the plain
  /// file once sealed.
  @override
  Map<String, Object?> get privateFields => {
    'budgetAlerted': _budgetAlerted.toList(),
    if (_budgetTold.isNotEmpty)
      'budgetTold': {
        for (final MapEntry(:key, value: at) in _budgetTold.entries)
          key: at.millisecondsSinceEpoch,
      },
    'noticeSalt': _noticeSalt?.value,
  };

  @override
  bool get noPrivate =>
      _budgetAlerted.isEmpty && _budgetTold.isEmpty && _noticeSalt == null;

  @override
  List<Object?> of(ReminderTopic topic) => switch (topic) {
    ReminderTopic.reminders => [
      _dueAlerts,
      _dailyNudge,
      _nudgeHour,
      _nudgeMinute,
      _exactReminders,
      _budgetAlerts,
    ],
  };

  // ---- the settings ----

  /// A notification on the day a recurring item or a card payment falls
  /// due (card payments two days before as well).
  bool get dueAlerts => _dueAlerts;
  var _dueAlerts = false;

  /// A nudge at [nudgeHour] on days nothing was recorded.
  bool get dailyNudge => _dailyNudge;
  var _dailyNudge = false;

  int get nudgeHour => _nudgeHour;
  var _nudgeHour = defaultNudgeHour;

  /// The hour the nudge comes at until one is chosen: nine in the
  /// evening, when the day's spending is done.
  static const defaultNudgeHour = 21;

  /// The minute past [nudgeHour] the nudge comes at.
  int get nudgeMinute => _nudgeMinute;
  var _nudgeMinute = 0;

  /// Reminders come on the minute, with the phone's alarm permission,
  /// rather than when the phone finds it convenient.
  bool get exactReminders => _exactReminders;
  var _exactReminders = false;

  /// A notification when a budget reaches its warning share, and again
  /// when it is used up. Off until the person turns it on, which asks the
  /// phone to allow notifications, as every kind of reminder does.
  bool get budgetAlerts => _budgetAlerts;
  var _budgetAlerts = false;

  /// The budget notifications already posted this month, as
  /// `<month>|<budget>|<level>`, so each comes once. Sealed: a budget is
  /// named by its category.
  Set<String> get budgetAlerted => Set.unmodifiable(_budgetAlerted);
  var _budgetAlerted = <String>{};

  /// This install's secret salt the budgets' notification tags are made
  /// under (a `NameId`), so a tag cannot be matched by guessing a name.
  /// Made at its first use and kept sealed; while the Keystore will not
  /// seal, kept plain as the other private fields are, so it stays the
  /// same from one start to the next (review 37), and sealed once it can
  /// be. Notices showing from before it was made are taken away once,
  /// their tags no longer wanted; [budgetAlerted] keeps them from coming
  /// again.
  NameSalt get noticeSalt {
    final kept = _noticeSalt;
    if (kept != null) return kept;
    final made = NameSalt.generate();
    change(() => _noticeSalt = made);
    return made;
  }

  NameSalt? _noticeSalt;

  /// When each of [budgetAlerted] still in the phone's plan was first
  /// seen: its notice is of that time. Sealed with them.
  Map<String, DateTime> get budgetTold => Map.unmodifiable(_budgetTold);
  var _budgetTold = <String, DateTime>{};

  /// Keeps [keys] as the budget notifications told, and [told] as the
  /// times of those still in the plan; those of earlier months are let go
  /// by the caller. Tells no one.
  void budgetsTold(Set<String> keys, Map<String, DateTime> told) => change(() {
    _budgetAlerted = {...keys};
    _budgetTold = {...told};
  });

  void update({
    bool? dueAlerts,
    bool? dailyNudge,
    int? nudgeHour,
    int? nudgeMinute,
    bool? exactReminders,
    bool? budgetAlerts,
  }) => change(() {
    _dueAlerts = dueAlerts ?? _dueAlerts;
    _dailyNudge = dailyNudge ?? _dailyNudge;
    _nudgeHour = (nudgeHour ?? _nudgeHour).clamp(0, 23);
    _nudgeMinute = (nudgeMinute ?? _nudgeMinute).clamp(0, 59);
    _exactReminders = exactReminders ?? _exactReminders;
    _budgetAlerts = budgetAlerts ?? _budgetAlerts;
  });
}
