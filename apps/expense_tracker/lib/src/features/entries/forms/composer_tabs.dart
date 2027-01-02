import '../../../core/ledger/ledger.dart';
import '../model/compose_draft.dart';
import '../model/compose_form.dart';
import 'pad_typing.dart';

/// The forms of 記一筆's tabs while the sheet is open: what was typed on
/// the tabs left, which form put aside was taken up, whether anything
/// changed since a tab opened, and what the book keeps of it all. The
/// state shows the form and says what is pressed.
///
/// What is half typed is never lost to the phone: as the app leaves the
/// screen ([appLeft]) every tab written in is kept in the book, and it
/// stays there until the sheet is left on purpose ([saved], [putAside] or
/// [closed]). A book locked or an app closed meanwhile leaves no such
/// word, so the forms are there the next time 記一筆 opens.
final class ComposerTabs {
  ComposerTabs(this.form, this._typing);

  /// The fields of the tab shown.
  final ComposeForm form;

  /// What its keypad has typed.
  final PadTyping _typing;

  Ledger get _ledger => form.ledger;

  /// This ledger's forms put aside, by tab.
  ComposeDrafts get _drafts => ComposeDrafts(
    _ledger.drafts,
    _ledger.attachmentCommands,
    _ledger.categories,
  );

  /// What each tab kept as the app left had put aside before, as text, put
  /// back when the sheet is left on purpose.
  final _before = <ComposeMode, String?>{};

  /// The app is off the screen: its leaving is told more than once.
  var _away = false;

  /// The sheet is being left on purpose: nothing more is kept of it.
  var _done = false;

  /// The tabs whose form put aside was taken up here: done with once the
  /// form is kept.
  final _taken = <ComposeMode>{};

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

  /// Whether this tab differs from how it opened, its photo aside; a sum
  /// that came to no amount is typed all the same.
  bool get _typedOn => _typing.sum != null || formPrint(form) != _opened;

  bool get _tabChanged => form.receipt != _photo || _typedOn;

  /// Whether this tab, or one left, differs from how it opened.
  bool get changed => _left.isNotEmpty || _tabChanged;

  /// What [tab] had put aside before anything typed here was kept there.
  String? _asideOn(ComposeMode tab) =>
      _before.containsKey(tab) ? _before[tab] : _ledger.drafts.of(tab.name);

  /// Whether a form put aside waits on [tab].
  bool keptOn(ComposeMode tab) => _asideOn(tab) != null;

  /// Starts on the form put aside on this tab, if there is one.
  void takeUp() {
    final tab = form.tab;
    final draft = ComposeDraft.read(_asideOn(tab), _ledger.categories.all);
    if (draft == null) return;
    _fill(draft);
    _taken.add(tab);
  }

  /// Fills the form from [draft], and what it paid for others. One left on
  /// 今天 is for [today]: by default the day the form was opened for.
  void _fill(ComposeDraft draft, {DateTime? today}) {
    form.restore(draft.entry, draft.receipt, picked: draft.picked);
    form.date = draft.dateOn(today ?? form.day ?? _ledger.today);
    if (draft.lent != null && form.mode == ComposeMode.expense) {
      form.lent = draft.lent;
      form.notePeopleGone();
    }
    if (draft.price case final price? when form.trading) form.price = price;
    _typing.resume(draft.sum);
  }

  /// The form as it stands, to put aside.
  ComposeDraft get _asDraft =>
      ComposeDraft.of(form, _ledger.today, sum: _typing.sum);

  /// Moves to another tab: the fields start afresh, as that tab's draft
  /// left them, or as they were typed before it was left. A receipt photo
  /// already chosen stays, unless the draft brings its own: the photo is
  /// of what was bought or paid, whichever kind of entry it turns out to
  /// be.
  void switchTo(ComposeMode mode) {
    final photo = form.receipt;
    if (mode != form.tab && _typedOn) {
      _left[form.tab] = _asDraft.withoutPhoto;
    }
    form
      ..switchTo(mode)
      ..receipt = null;
    _typing.forget();
    final typed = _left.remove(mode);
    // One left that did not start from the form put aside there is no
    // change of that one.
    if (form.editing == null && (typed == null || _taken.contains(mode))) {
      takeUp();
    }
    noteOpened();
    if (typed != null) {
      _fill(typed, today: _ledger.today);
      form.receipt = photo;
    }
    form.receipt ??= photo;
  }

  /// What 全部清掉 took away last, and how the tab had opened; null when
  /// nothing was lost.
  _Cleared? _cleared;

  /// Whether 復原 can put back what 全部清掉 took away: while nothing has
  /// been written since in its place.
  bool get canPutBack => _cleared?.tab == form.tab && !_tabChanged;

  /// 全部清掉: this tab afresh, its form put aside gone too; [putBack]
  /// brings it all back.
  void clear() {
    final tab = form.tab;
    final was = (
      tab: tab,
      form: _asDraft,
      more: form.more,
      opened: _opened,
      photo: _photo,
      // The form put aside that this one came from, if it did.
      aside: _taken.contains(tab) ? _asideOn(tab) : null,
    );
    final written = (formPrint(form), form.receipt, _typing.sum);
    if (_before.containsKey(tab)) _restoreAside(tab);
    if (_taken.remove(tab)) _drafts.remove(tab);
    form
      ..mode = tab
      ..fresh();
    _typing.forget();
    noteOpened();
    final lost = written != (formPrint(form), form.receipt, null);
    _cleared = lost || was.aside != null ? was : null;
  }

  /// 復原 of [clear]: the form, its photo and the form put aside as they
  /// were.
  void putBack() {
    final was = _cleared;
    if (was == null || !canPutBack) return;
    _cleared = null;
    if (was.aside case final aside?) {
      _ledger.attachmentCommands.setDraft(was.tab.name, aside);
      _taken.add(was.tab);
    }
    _fill(was.form, today: _ledger.today);
    form.more = was.more;
    _opened = was.opened;
    _photo = was.photo;
  }

  /// A new entry written part way is kept as the app leaves, so neither a
  /// phone short of memory closing the app nor the lock loses any of it:
  /// it is there, with its photo, the next time 記一筆 opens.
  void appLeft() {
    if (_away || _done) return;
    _away = true;
    _keep({..._left, if (_tabChanged) form.tab: _asDraft});
  }

  /// Back on the screen: what was kept stays until the sheet is left, as
  /// the book may be about to lock.
  void appBack() => _away = false;

  /// Keeps [forms] and nothing else of this sheet.
  void _keep(Map<ComposeMode, ComposeDraft> forms) {
    for (final tab in [..._before.keys]) {
      if (!forms.containsKey(tab)) _restoreAside(tab);
    }
    forms.forEach((tab, draft) {
      final before = _before.putIfAbsent(
        tab,
        () => _ledger.drafts.of(tab.name),
      );
      // One taken up here goes on as this; one never seen waits under it.
      _drafts[tab] = draft.over(
        _taken.contains(tab) ? ComposeDraft.read(before)?.under : before,
      );
    });
  }

  void _restoreAside(ComposeMode tab) =>
      _ledger.attachmentCommands.setDraft(tab.name, _before.remove(tab));

  /// The sheet was left on purpose: nothing typed here stays kept but what
  /// [saved] or [putAside] left.
  void closed() {
    _done = true;
    [..._before.keys].forEach(_restoreAside);
  }

  /// The form is kept as an entry: what was put aside on its tab is done
  /// with, if the form came from it.
  void saved() {
    closed();
    if (_taken.contains(form.tab)) _drafts.remove(form.tab);
  }

  /// 暫存: the form, with what was typed on the tabs left, each on its
  /// own; the tabs kept, in their order. A tab only passed through is not,
  /// but with nothing typed anywhere it is the one meant.
  List<ComposeMode> putAside() {
    final forms = {
      ..._left,
      if (_tabChanged || _left.isEmpty) form.tab: _asDraft,
    };
    _keep(forms);
    _before.clear();
    _done = true;
    return [
      for (final tab in ComposeForm.tabs)
        if (forms.containsKey(tab)) tab,
    ];
  }
}

/// What [ComposerTabs.clear] took away.
typedef _Cleared = ({
  ComposeMode tab,
  ComposeDraft form,
  bool more,
  String opened,
  String? photo,
  String? aside,
});
