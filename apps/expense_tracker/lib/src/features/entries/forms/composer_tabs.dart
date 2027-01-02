import '../../../core/ledger/ledger.dart';
import '../model/compose_draft.dart';
import '../model/compose_form.dart';

/// The forms of 記一筆's tabs while the sheet is open: what was typed on
/// the tabs left, which form put aside was taken up, whether anything
/// changed since a tab opened, and what the book keeps of it all. The
/// state shows the form and says what is pressed.
final class ComposerTabs {
  ComposerTabs(this.form);

  /// The fields of the tab shown.
  final ComposeForm form;

  Ledger get _ledger => form.ledger;

  /// This ledger's forms put aside, by tab.
  ComposeDrafts get _drafts => ComposeDrafts(
    _ledger.drafts,
    _ledger.attachmentCommands,
    _ledger.categories,
  );

  /// The form was put aside as the app went to the background, in case
  /// the phone closes it there; taken back when the app returns.
  var _keptAway = false;

  /// The draft that tab had before, put back when the app returns.
  String? _before;

  /// The tab whose form put aside was taken up: done with once kept.
  ComposeMode? _taken;

  /// What was typed on the tabs left, while the form is open: a swipe too
  /// many loses nothing. Without the photo, which goes along.
  final _left = <ComposeMode, ComposeDraft>{};

  /// The form and its photo as this tab opened (a draft taken back
  /// included), to ask before leaving changes.
  late String _opened;
  String? _photo;

  /// Takes the form as it stands for how this tab opened.
  void noteOpened() {
    _opened = formPrint(form);
    _photo = form.receipt;
  }

  /// Whether this tab, or one left, differs from how it opened.
  bool get changed =>
      _left.isNotEmpty || form.receipt != _photo || formPrint(form) != _opened;

  /// Whether a form put aside waits on [tab].
  bool keptOn(ComposeMode tab) => _ledger.drafts.of(tab.name) != null;

  /// Starts on the form put aside on this tab, if there is one.
  void takeUp() {
    final draft = _drafts[form.mode];
    if (draft != null) _take(draft);
  }

  /// Fills the form from [draft], and what it paid for others. One left on
  /// 今天 is for [today]: by default the day the form was opened for.
  void _take(ComposeDraft draft, {DateTime? today}) {
    form.restore(draft.entry, draft.receipt, picked: draft.picked);
    form.date = draft.dateOn(today ?? form.day ?? _ledger.today);
    _taken = form.tab;
    if (draft.lent != null && form.mode == ComposeMode.expense) {
      form.lent = draft.lent;
      form.notePeopleGone();
    }
  }

  /// The form as it stands, to put aside.
  ComposeDraft get _asDraft => ComposeDraft.of(form, _ledger.today);

  /// Moves to another tab: the fields start afresh, as that tab's draft
  /// left them, or as they were typed before it was left. A receipt photo
  /// already chosen stays, unless the draft brings its own: the photo is
  /// of what was bought or paid, whichever kind of entry it turns out to
  /// be.
  void switchTo(ComposeMode mode) {
    final photo = form.receipt;
    if (mode != form.tab && formPrint(form) != _opened) {
      final ComposeDraft(:entry, :lent, :savedOn, :picked) = _asDraft;
      _left[form.tab] = ComposeDraft(entry, null, lent, savedOn, picked);
    }
    form
      ..switchTo(mode)
      ..receipt = null;
    final draft = _drafts[mode];
    if (draft != null && form.editing == null) _take(draft);
    noteOpened();
    if (_left.remove(mode) case final typed?) {
      final taken = _taken;
      _take(typed, today: _ledger.today);
      _taken = taken;
      form.receipt = photo;
    }
    form.receipt ??= photo;
  }

  /// 全部清掉: this tab afresh, its form put aside gone too.
  void clear() {
    _drafts.remove(form.tab);
    form
      ..mode = form.tab
      ..fresh();
    noteOpened();
  }

  /// A new entry written part way is kept as the app leaves, so a phone
  /// short of memory closing the app loses nothing: it is there, with
  /// its photo, the next time 記一筆 opens. Back in time, it is taken
  /// away again ([appBack]), unless it was put aside with 暫存 before.
  void appLeft() {
    if (_keptAway || (form.amount == 0 && form.receipt == null)) return;
    try {
      final draft = _asDraft;
      _before = _ledger.drafts.of(form.tab.name);
      _drafts[form.tab] = draft;
      _keptAway = true;
    } on Object {
      // A form that cannot be built yet is not worth keeping.
    }
  }

  void appBack() {
    if (!_keptAway) return;
    _keptAway = false;
    _ledger.attachmentCommands.setDraft(form.tab.name, _before);
  }

  /// The form is kept as an entry: what was put aside on its tab is done
  /// with, if the form came from it.
  void saved() {
    if (_taken == form.tab) _drafts.remove(form.tab);
  }

  /// 暫存: the form, with what was typed on the tabs left, each on its
  /// own.
  void putAside() {
    _keptAway = false;
    _left.forEach((tab, typed) => _drafts[tab] = typed);
    _drafts[form.tab] = _asDraft;
  }
}
