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
import 'composer_tabs.dart';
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

  /// The forms of the tabs, those left and those put aside included.
  late final _tabs = ComposerTabs(
    form,
    typing,
    drafts: ComposeDrafts(
      composerLedger.drafts,
      composerLedger.attachmentCommands,
      composerLedger.categories,
    ),
    today: () => composerLedger.today,
  );

  /// A choice open in place of the form, if any.
  ComposerPage? _page;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(takeLeftoverPhoto());
    _tabs.noteOpened();
    if (widget.entry == null && widget.draft == null && form.refunded == null) {
      _tabs
        ..takeUp()
        ..noteOpened();
    }
    note
      ..text = form.note
      ..addListener(() => form.note = note.text);
    shownProblem ??= refusedSum;
    if (widget.start case final start?) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_begin(start));
      });
    }
  }

  /// The sheet's own way out, watched once it is on it.
  ModalRoute<Object?>? _route;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route == null || route == _route) return;
    _route = route;
    // Left by the person, whichever way; a book locked takes the sheet
    // away without this.
    route.popped.then((_) => _tabs.closed()).ignore();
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

  /// Whether the form is a new entry of its own, which can be put aside:
  /// not one being changed or looked at, a purchase read or a refund,
  /// each of which is still there where it was opened from.
  bool get _ownEntry => !_changing && _heard == null && form.refunded == null;

  /// The tab of a new entry half written here, which [putAside] keeps; null
  /// when there is none.
  ComposeMode? get halfWritten => _ownEntry && _tabs.changed ? form.tab : null;

  /// Whether there is anything to ask about before leaving; of an entry
  /// only looked at never.
  bool get _changed => !viewing && _tabs.changed;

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

  /// 全部清掉, which [putBackCleared] takes back while [cleared].
  void _clear() => _refilled(_tabs.clear);
  void putBackCleared() => _refilled(_tabs.putBack);
  bool get cleared => !viewing && _tabs.canPutBack;

  /// Shows the form after [fill] filled it all at once.
  void _refilled(VoidCallback fill) => setState(() {
    fill();
    shownProblem = refusedSum;
    _showNote();
  });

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

  /// Moves to another tab ([ComposerTabs.switchTo] says what is there).
  void _switch(ComposeMode mode) {
    if (mode != form.mode) _refilled(() => _tabs.switchTo(mode));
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
  late final typing = PadTyping(form);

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

  /// A new entry written part way outlives the app being closed while it
  /// is away ([ComposerTabs.appLeft]).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_ownEntry) return;
    switch (state) {
      case AppLifecycleState.paused || AppLifecycleState.hidden:
        _tabs.appLeft();
      case AppLifecycleState.resumed:
        _tabs.appBack();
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
      setState(
        () => shownProblem = describeProblem(error, figures: form.figures),
      );
      return;
    }
    _tabs.saved();
    EditGuard.close(context, (ComposeOutcome.saved, entry));
  }

  /// 暫存: keeps the form for the next time, and closes it.
  void putAside() {
    final kept = _tabs.putAside();
    showNote(context, draftKeptNote([for (final tab in kept) tab.label]));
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
      onDiscard: gone != null ? () => _leaveOut(gone) : putAside,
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
                  if (tab != form.tab && _tabs.keptOn(tab)) i,
              },
              onChanged: (i) => _switch(ComposeForm.tabs[i]),
              onReset: _clear,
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
