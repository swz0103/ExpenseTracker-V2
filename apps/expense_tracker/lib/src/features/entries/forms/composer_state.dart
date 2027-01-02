import 'dart:async';

import 'package:flutter/material.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/spacing.dart';
import 'package:design/words/words.dart';
import 'package:ledger_captures/ledger_captures.dart' show CaptureWords;

import '../../../core/ledger/ledger.dart';
import '../model/compose_draft.dart';
import '../model/compose_form.dart';
import '../model/compose_form_transfer.dart';
import '../../../core/messages/compose_messages.dart';
import '../../../core/messages/problem_messages.dart';
import 'receipt_images.dart';
import 'compose_widgets.dart';
import 'entry_view_card.dart';
import 'compose_actions.dart';
import 'fields_fold.dart';
import 'form_foot.dart';
import 'form_frame.dart';
import 'form_rows.dart';
import 'composer.dart';
import 'composer_fields.dart';
import 'composer_lend.dart';
import 'composer_extras.dart';
import 'composer_layout.dart';
import 'composer_pickers.dart';
import 'composer_amount.dart';
import 'pad_typing.dart';

class ComposerState extends State<Composer>
    with WidgetsBindingObserver
    implements ComposeActions {
  /// The fields and their rules.
  @override
  late final ComposeForm form = ComposeForm(
    widget.ledger,
    type: widget.type,
    editing: widget.entry,
    draft: widget.draft,
    day: widget.day,
    refunded: widget.refundOf,
    brokerDiscount: widget.brokerDiscount,
    brokerMinimums: widget.brokerMinimums,
  );

  @override
  final note = TextEditingController();
  late String? shownProblem = widget.note;

  /// Shown first, 編輯 unlocking it; opened with a note, to change.
  @override
  late var viewing =
      widget.entry != null && widget.note == null && widget.start == null;

  Ledger get composerLedger => widget.ledger;

  /// The purchase of 通知匣 the form is opened for, if any.
  late final _heard = composerLedger.captures.ofEntry(widget.draft?.id ?? '');

  /// Whether it is changed, not made: an entry, or a purchase read; one no
  /// reader could read is written as a new entry.
  late final _changing =
      widget.entry != null || (_heard != null && _heard.text == null);

  /// This ledger's forms put aside, by tab.
  ComposeDrafts get _drafts => ComposeDrafts(
    composerLedger.drafts,
    composerLedger.attachmentCommands,
    composerLedger.categories,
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

  /// A choice open in place of the form, if any.
  ComposerPage? _page;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(takeLeftoverPhoto());
    if (widget.entry == null && widget.draft == null && form.refunded == null) {
      final draft = _drafts[form.mode];
      if (draft != null) _takeDraft(draft);
    }
    note
      ..text = form.note
      ..addListener(() => form.note = note.text);
    _noteOpened();
    if (widget.start case final start?) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_begin(start));
      });
    }
  }

  /// Opens what [start] asks for, as its card in the form would.
  Future<void> _begin(ComposeStart start) async {
    switch (start) {
      case ComposeStart.date:
        await chooseDate();
      case ComposeStart.lend:
        if (form.mode == ComposeMode.expense && !form.foreign) {
          await chooseLent();
        }
    }
  }

  /// The form and its photo as this tab opened (a draft taken back
  /// included), to ask before leaving changes.
  late String _opened;
  String? _photo;

  void _noteOpened() {
    _opened = formPrint(form);
    _photo = form.receipt;
  }

  /// Whether this tab, or one left, differs from how it opened; an entry
  /// only looked at never.
  bool get _changed =>
      !viewing &&
      (_left.isNotEmpty ||
          form.receipt != _photo ||
          formPrint(form) != _opened);

  /// Fills the form from [draft], and what it paid for others. One left on
  /// 今天 is for [today]: by default the day the form was opened for.
  void _takeDraft(ComposeDraft draft, {DateTime? today}) {
    form.restore(draft.entry, draft.receipt, picked: draft.picked);
    form.date = draft.dateOn(today ?? widget.day ?? composerLedger.today);
    _taken = form.tab;
    if (draft.lent != null && form.mode == ComposeMode.expense) {
      form.lent = draft.lent;
      form.notePeopleGone();
    }
  }

  /// The form as it stands, to put aside.
  ComposeDraft get _asDraft => ComposeDraft.of(form, composerLedger.today);

  /// Shows the form's note again after the form filled it afresh.
  void _showNote() {
    if (note.text != form.note) note.text = form.note;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    // Answers a choice still open with none, without building again: the
    // sheet is going away (still mounted until super.dispose).
    final page = _page;
    _page = null;
    page?.close();
    note.dispose();
    super.dispose();
  }

  /// Starts the current tab afresh.
  void _fresh() {
    form.fresh();
    typing.keys = null;
    shownProblem = null;
    _showNote();
  }

  /// 代墊 from the expense tab, 對方還錢 from the income tab.
  @override
  void lend({required bool back}) {
    update(() {
      form.lend(back: back);
      if (back) form.payAll();
    });
    if (form.people.isEmpty) unawaited(choosePerson());
  }

  /// Back from 代墊 or 對方還錢 to a plain entry of the same tab.
  @override
  void unlend() => update(() {
    form.mode = form.tab;
    form.paying = {};
  });

  /// Opens a choice inside the sheet in place of the form, titled
  /// [title]; [build] is given what to call with the value chosen. The
  /// arrow back or the phone's back returns to the form with none.
  Future<T?> openPage<T>(
    String title,
    Widget Function(ValueChanged<T> done) build,
  ) {
    _page?.close();
    final result = Completer<T?>();
    late final ComposerPage page;
    void finish(T? value) {
      if (result.isCompleted) return;
      result.complete(value);
      if (identical(_page, page)) update(() => _page = null);
    }

    page = ComposerPage(title, build(finish), () => finish(null));
    update(() => _page = page);
    return result.future;
  }

  /// A category picked ([ComposeForm.pickCategory] says what else moves).
  @override
  void pickCategoryName(String name) => update(() => form.pickCategory(name));

  /// Moves to another tab: the fields start afresh, as that tab's draft
  /// left them, or as they were typed before it was left. A receipt photo
  /// already chosen stays, unless the draft brings its own: the photo is
  /// of what was bought or paid, whichever kind of entry it turns out to
  /// be.
  void _switch(ComposeMode mode) {
    if (mode == form.mode) return;
    final photo = form.receipt;
    if (mode != form.tab && formPrint(form) != _opened) {
      final ComposeDraft(:entry, :lent, :savedOn, :picked) = _asDraft;
      _left[form.tab] = ComposeDraft(entry, null, lent, savedOn, picked);
    }
    setState(() {
      form
        ..switchTo(mode)
        ..receipt = null;
      final draft = _drafts[mode];
      if (draft != null && widget.entry == null) _takeDraft(draft);
      _noteOpened();
      if (_left.remove(mode) case final typed?) {
        final taken = _taken;
        _takeDraft(typed, today: composerLedger.today);
        _taken = taken;
        form.receipt = photo;
      }
      form.receipt ??= photo;
      shownProblem = null;
      _showNote();
    });
  }

  /// The tab before or after this one, by a swipe across the form; none at
  /// either end, nor where there are no tabs.
  VoidCallback? _beside(int by) {
    final to = ComposeForm.tabs.indexOf(form.tab) + by;
    return !_tabbed || to < 0 || to >= ComposeForm.tabs.length
        ? null
        : () => _switch(ComposeForm.tabs[to]);
  }

  /// Whether the kinds of entry stand along the top: on a new entry.
  bool get _tabbed => form.refunded == null && !viewing && !_changing;

  @override
  Color get color {
    if (form.refunded != null) return AppColors.positive;
    return form.tab.color;
  }

  /// What the tabs do not say: an entry being changed, money paid for
  /// someone or paid back, a refund. Shown as small tags under the top
  /// row; a new plain entry needs none.
  List<(String, Color)> get _marks => [
    if (form.refunded != null) (Words.refund, AppColors.positive),
    if (_changing && !viewing) ('編輯中', AppColors.accent),
  ];

  @override
  final typing = PadTyping();

  /// Whether the keypad stands under the form: while an entry is written.
  @override
  bool get padShown => !viewing;

  @override
  Future<String?> newCategory() => makeCategory();

  @override
  void split() => setState(form.toggleSplit);

  @override
  void evenly() => setState(form.evenly);

  /// A category from the whole list while splitting: added as a part,
  /// unless it is one already.
  @override
  Future<void> addPart() async {
    final name = await chooseCategory(null);
    if (name == null) return;
    final parts = form.parts ?? const [];
    if (parts.any((p) => p.$1 == name)) return;
    setState(() => form.addPart(name));
  }

  @override
  Future<void> editPart(int index) async {
    final parts = form.parts;
    if (parts == null) return;
    final (name, value) = parts[index];
    final amount = await askAmount(name, value, drop: SplitWords.drop);
    if (amount == null) return;
    setState(() => form.setPart(index, amount));
  }

  @override
  void changeTrade(EntryType trade) => setState(() => form.changeTrade(trade));

  /// A new entry written part way is kept as the app leaves, so a phone
  /// short of memory closing the app loses nothing: it is there, with
  /// its photo, the next time 記一筆 opens. Back in time, it is taken
  /// away again, unless it was put aside with 暫存 before.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_changing || _heard != null || form.refunded != null) return;
    switch (state) {
      case AppLifecycleState.paused || AppLifecycleState.hidden:
        if (_keptAway || (form.amount == 0 && form.receipt == null)) {
          return;
        }
        try {
          final draft = _asDraft;
          _before = composerLedger.drafts.of(form.tab.name);
          _drafts[form.tab] = draft;
          _keptAway = true;
        } on Object {
          // A form that cannot be built yet is not worth keeping.
        }
      case AppLifecycleState.resumed:
        if (!_keptAway) return;
        _keptAway = false;
        composerLedger.attachmentCommands.setDraft(form.tab.name, _before);
      default:
        break;
    }
  }

  void _submit() {
    final problem = refusedSum ?? form.problem;
    if (problem != null) {
      setState(() => shownProblem = problem);
      return;
    }
    final made = form.buildAll(), entry = made.first;
    try {
      composerLedger.entryCommands.save(
        made,
        replacing: form.openedIds,
        updating: form.prepaidLoan,
        updatingLoan: form.prepaidUpdate,
        adding: feeCategoriesFor(form, made),
        receipt: form.receipt,
        receiptOn: entry.id,
      );
    } on LedgerProblem catch (error) {
      // Said to the person below the form, as anywhere else.
      setState(() => shownProblem = describeProblem(error));
      return;
    }
    if (_taken == form.tab) _drafts.remove(form.tab);
    EditGuard.close(context, (ComposeOutcome.saved, entry));
  }

  void _putAside() {
    _keptAway = false;
    // With what was typed on the tabs left, each on its own.
    _left.forEach((tab, typed) => _drafts[tab] = typed);
    _drafts[form.tab] = _asDraft;
    showNote(context, draftKeptNote(form.tab.label));
    EditGuard.close(context);
  }

  /// Closes for [gone] to be deleted, or left out of 通知匣.
  void _leaveOut(Entry gone) =>
      EditGuard.close(context, (ComposeOutcome.deleted, gone));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: note,
    builder: (context, _) => EditGuard(changed: _changed, child: _body()),
  );

  Widget _body() {
    if (_page case final page?) {
      return SubpageFrame(
        title: page.title,
        onBack: page.close,
        body: page.body,
      );
    }
    final entry = widget.entry;
    // An entry looked at shows its own card, not the form, until 編輯.
    final looked = viewing && entry != null && form.refunded == null;
    final fields = looked ? const <Widget>[] : kindFields();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (looked)
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                Space.s5,
                Space.s1,
                Space.s5,
                0,
              ),
              child: EntryView(
                ledger: composerLedger,
                entry: entry,
                mode: form.mode,
                marks: _marks,
                photos: widget.photos,
                receipt: form.receipt,
              ),
            ),
          )
        else
          Flexible(
            child: SidewaysSteps(
              onPrevious: _beside(-1),
              onNext: _beside(1),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: formOf(_top(entry), fields),
              ),
            ),
          ),
        // In reach however long the form is.
        _foot(entry, fields),
        if (padShown) lowerPanel(actionWord, _submit),
      ],
    );
  }

  /// The foot of the sheet: what an entry looked at offers, or what is
  /// done with the form other than keeping it.
  Widget _foot(Entry? entry, List<Widget> fields) {
    final gone = entry ?? (_heard == null ? null : widget.draft);
    if (viewing) {
      final canRefund =
          entry != null &&
          entry.type == EntryType.expense &&
          composerLedger.entryQueryService.refundable(entry) > 0;
      return FormFooter(
        discard: Words.delete,
        discardColor: AppColors.danger,
        onDiscard: () => _leaveOut(gone!),
        onRefund: canRefund
            ? () => EditGuard.close(context, (ComposeOutcome.refund, entry))
            : null,
        action: Words.edit,
        actionColor: AppColors.accent,
        onAction: () => setState(() => viewing = false),
      );
    }
    return FormFoot(
      fold: fields.whereType<FieldsFold>().lastOrNull,
      discard: entry != null
          ? Words.delete
          : _heard != null
          ? CaptureWords.skip
          : '暫存',
      glyph: entry != null
          ? Glyph.trash
          : _heard != null
          ? Glyph.skip
          : Glyph.archive,
      danger: entry != null,
      onDiscard: gone != null ? () => _leaveOut(gone) : _putAside,
    );
  }

  /// The top, which stays put: the kind of entry, or what is being
  /// changed, and the marks on it.
  Widget _top(Entry? entry) {
    final refunded = form.refunded;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.s4, 0, Space.s4, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (refunded != null)
            Padding(
              padding: const EdgeInsets.only(right: Space.s2, bottom: Space.s1),
              child: OriginalEntryTile(ledger: composerLedger, entry: refunded),
            )
          else if (viewing)
            Center(child: Pill(form.mode.label, color: form.mode.color))
          else if (_tabbed)
            EntryTypeTabs(
              labels: [for (final m in ComposeForm.tabs) m.label],
              selected: ComposeForm.tabs.indexOf(form.tab),
              color: form.tab.color,
              kept: {
                for (final (i, tab) in ComposeForm.tabs.indexed)
                  if (tab != form.tab &&
                      composerLedger.drafts.of(tab.name) != null)
                    i,
              },
              onChanged: (i) => _switch(ComposeForm.tabs[i]),
              onReset: () => setState(() {
                _drafts.remove(form.tab);
                form.mode = form.tab;
                _fresh();
                _noteOpened();
              }),
            ),
          if (_marks.isNotEmpty) FormMarks(_marks),
        ],
      ),
    );
  }

  /// A word on the scan in the form itself: a note at the foot of the
  /// screen would sit under the sheet, out of sight.
  void sayNote(String words) => update(() => shownProblem = words);

  @override
  void update(VoidCallback change) {
    if (mounted) setState(change);
  }

  // What the sections of the form ask of it (ComposeActions).

  @override
  Future<int?> ask(String title, int initial, {String unit = homeCode}) =>
      askAmount(title, initial, unit: unit);

  @override
  Future<void> calculate() => typeAmount();

  @override
  Future<void> pickHolding() => chooseHolding();

  @override
  Widget hero({Widget? under, String? unit}) =>
      amountHero(under: under, unit: unit);

  @override
  Widget pair(Widget left, Widget right) => pairCards(left, right);

  @override
  Widget accountPick(String label) => accountCard(label);

  @override
  Widget datePick() => dateCard();

  @override
  ReceiptImages? get photos => widget.photos;

  @override
  Future<void> pickMerchant() => chooseMerchant();

  @override
  Future<void> pickTags() => chooseTags();

  @override
  Widget receiptSquare(ReceiptImages photos) => receiptBeside(photos);

  @override
  bool get editing => widget.entry != null;

  @override
  Future<void> pickPerson() => choosePerson();

  @override
  Future<void> pickLent() => chooseLent();

  @override
  Widget categories({required bool expense}) =>
      CategoryFields(this).row(expense: expense);

  @override
  bool get fresh => !viewing && widget.entry == null && widget.draft == null;

  @override
  bool get canScan => widget.scan != null;

  @override
  Future<void> scanInvoice() => scanPaperInvoice();

  @override
  Future<String?> pickCategory(String? selected) => chooseCategory(selected);
}
