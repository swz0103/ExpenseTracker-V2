import '../../../core/formatting/json_fields.dart';
import '../../../core/platform/saved_state.dart';
import 'milestones.dart';

/// The part of [AccountSettings] to follow.
enum AccountTopic {
  /// How far apart the net worth's milestones are.
  milestones,
}

/// What 帳戶 keeps of the person's choices on this phone, in a file of its
/// own (`StateFolder`): how far apart the milestones of the net worth are
/// (改目標). Not in the book: it is how this phone shows a figure, and an
/// older version could not restore a backup with rows it does not know.
final class AccountSettings extends SavedState<AccountTopic> {
  /// Kept in memory only, as in the preview and most tests, until kept in
  /// its file (`StateFolder.keep`).
  AccountSettings() : super(AccountTopic.values);

  static const savedAs = StatePart('accounts', keys: ['milestoneStep']);

  var _milestoneStep = Milestones.defaultStep;

  @override
  StatePart get part => savedAs;

  @override
  void readPlain(JsonFields json) {
    final step = json.whole('milestoneStep');
    // One this app never writes, such as 0, would leave no marks to draw.
    _milestoneStep = step != null && step > 0 && Milestones.stepOf(step) == step
        ? step
        : Milestones.defaultStep;
  }

  @override
  Map<String, Object?> get plainFields => {'milestoneStep': _milestoneStep};

  @override
  List<Object?> of(AccountTopic topic) => switch (topic) {
    AccountTopic.milestones => [_milestoneStep],
  };

  /// How far apart the milestones of the net worth are, in whole NT$.
  int get milestoneStep => _milestoneStep;

  /// Sets the milestones [step] apart from now on.
  void setMilestoneStep(int step) => change(() => _milestoneStep = step);
}
