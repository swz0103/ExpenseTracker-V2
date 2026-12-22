import 'package:design/design_system.dart';
import 'package:design/dialogs.dart' show confirm;
import 'package:design/display/amount.dart';
import 'package:design/display/date.dart';
import 'package:design/glyphs.dart';
import 'package:design/shape.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:domain/data_exchange.dart'
    show FileText, TextRead, TextUnreadable;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ledger_accounts/model.dart' show Account;
import 'package:ledger_entries/model.dart';

import '../calc/import_file.dart';
import '../model/import_book.dart';
import '../model/import_reads.dart';
import '../model/words.dart';
import 'import_account_choices.dart';
import 'import_looks.dart';
import 'import_read_notes.dart';

/// The colours of the two imports, as on 匯入與匯出.
const _csvColor = Palette.periwinkle;
const _invoiceColor = Palette.gold;

/// Opens the import page: CSV lines, or the e-invoice export when
/// [invoices] is set, pasted in or read from a file, and added to
/// [book]. A file is offered when the book has [ImportReads.files];
/// without them only pasting is.
Future<void> importInto(
  BuildContext context,
  ImportExportBook book, {
  bool invoices = false,
}) async {
  if (!await book.looks.ensureAccount(context, book.view) || !context.mounted) {
    return;
  }
  await openFullScreen<void>(
    context,
    (_) => ImportPage(book: book, invoices: invoices),
  );
}

/// 匯入: first two big squares, 貼上 and 選檔案, with an example and one
/// line on what is read. Once something is read: the main card (how many,
/// their total, 略過 N 行 ⓘ listing why), one strip for the account, the
/// accounts and categories that will be added in gold, each entry under
/// its day with a tick, and 匯入 N 筆 fixed at the bottom.
class ImportPage extends StatefulWidget {
  const ImportPage({super.key, required this.book, required this.invoices});

  final ImportExportBook book;
  final bool invoices;

  @override
  State<ImportPage> createState() => _ImportPageState();
}

class _ImportPageState extends State<ImportPage> {
  var _text = '';

  /// What the import reads of the book, as of the latest read.
  late ImportBook _book = widget.book.importBook();
  late var _account = _first();
  Import? _found;

  /// How the person chose to read the file's 支出 in the preview (review
  /// 70, 2); null for the way found from its lines.
  SpendingSigns? _signs;

  /// What the positive amounts of a file with no 類型 column are, as the
  /// person said for this file (D155): asked again for each file read,
  /// never kept beyond it.
  UntypedReading? _untyped;

  /// The account the person chose for each name of the file that is more
  /// than one of the book's ([Import.asking], COR-01), by id: for this
  /// file only, asked again for each file read.
  var _chosenAccounts = <AccountKey, String>{};

  /// The first lines of each question asked of this file, by its key:
  /// what a choice made is told by once its question is gone (review
  /// 121, R121-2).
  var _askedLines = <AccountKey, List<LineExample>>{};

  /// The lines of the file unticked, left out of the import, by their
  /// line in the file ([Import.lineOf]): a reading the other way may make
  /// more or fewer entries of the file, so a place would name another
  /// line (review 83, 3). The lines the person decides on (D147) start
  /// here.
  final _left = <int>{};

  /// The lines of [_left] D147 unticked on the latest read, the person
  /// not having touched them since: a flip of the reading drops them, as
  /// its lines are flagged anew (review 80, 5).
  final _leftAsDoubtful = <int>{};

  /// The lines decided on (D147), by their line in the file, booked the
  /// other way: by line, as [_left], so a read again keeps them (review
  /// 110, R110-7).
  final _otherWay = <int>{};

  /// The lines the person ticked, unticked or read the other way
  /// themselves: kept as decided when the file is read again for another
  /// 沒填帳戶時 account (review 110, R110-7).
  final _decided = <int>{};

  /// The ids of [found]'s entries on the lines read the other way.
  Set<String> _otherWayIn(Import found) => {
    for (final (i, e) in found.entries.indexed)
      if (_otherWay.contains(found.lineOf(i))) e.id,
  };

  Color get _color => widget.invoices ? _invoiceColor : _csvColor;

  String _first() {
    final open = widget.book.reads.openAccounts;
    if (!widget.invoices) return open.first.id;
    final home = [
      for (final a in open)
        if (a.currency == homeCode) a,
    ];
    for (final a in home) {
      if (a.kind == AccountKind.card) return a.id;
    }
    return (home.isEmpty ? open : home).first.id;
  }

  /// Which read is the latest: one finished after a later one began is
  /// not shown.
  var _reading = 0;

  /// What the read shown ([_found]) was read with: put back when a later
  /// read fails, so the card never names an account, or a reading, other
  /// than the one its lines are booked with (review 113, R113-3).
  ({
    String text,
    String account,
    SpendingSigns? signs,
    UntypedReading? untyped,
    Map<AccountKey, String> accounts,
  })?
  _shownWith;

  /// What was read of a file with no 類型, focused once answered, so a
  /// screen reader lands on it (review 110, R110-5).
  final _readFocus = FocusNode(debugLabel: 'importUntypedRead');

  @override
  void dispose() {
    _readFocus.dispose();
    super.dispose();
  }

  /// Reads [_text] again; [keepLeft] keeps the lines the person unticked,
  /// as a flip of the reading does (the same lines, read the other way:
  /// review 73 #5, by line: review 83, 3); [keepDecided] keeps every line
  /// the person decided on, a D147 one read the other way included, as
  /// another 沒填帳戶時 account reads the same lines (review 110, R110-7).
  /// A file that cannot be read is said so and recorded (R110-8), and
  /// what the read shown was read with is put back ([_shownWith]).
  Future<void> _read({bool keepLeft = false, bool keepDecided = false}) async {
    final book = widget.book.importBook();
    final looks = widget.book.looks;
    final reading = ++_reading;
    final Import found;
    try {
      found = await _readOf(book);
    } on Object catch (error, stack) {
      // Kept in the app's error log by looks.record (ErrorLog.record).
      looks.record(importReadingWhatWords, error, stack);
      if (!mounted) return;
      if (reading == _reading) {
        if (_shownWith case final was?) {
          setState(() {
            _text = was.text;
            _account = was.account;
            _signs = was.signs;
            _untyped = was.untyped;
            _chosenAccounts = was.accounts;
          });
        }
      }
      showNote(context, importUnreadableFileWords);
      return;
    }
    if (!mounted || reading != _reading) return;
    // An answer the read did not follow is never shown as chosen (review
    // 129, R129-3): asked again if its question still is.
    if (found.stale.isNotEmpty) {
      _chosenAccounts = {
        for (final MapEntry(:key, :value) in _chosenAccounts.entries)
          if (!found.stale.contains(key)) key: value,
      };
    }
    _shownWith = (
      text: _text,
      account: _account,
      signs: _signs,
      untyped: _untyped,
      accounts: _chosenAccounts,
    );
    setState(() {
      if (keepLeft || keepDecided) {
        _left.removeAll(_leftAsDoubtful);
      } else {
        _left.clear();
      }
      _leftAsDoubtful.clear();
      if (!keepDecided) {
        _otherWay.clear();
        _decided.clear();
      }
      for (final (i, e) in found.entries.indexed) {
        final line = found.lineOf(i);
        if (found.doubtful.containsKey(e.id) &&
            !found.ticked.contains(e.id) &&
            !_decided.contains(line) &&
            _left.add(line)) {
          _leftAsDoubtful.add(line);
        }
      }
      _found = found;
      _book = book;
      _askedLines = {
        ..._askedLines,
        for (final q in found.asking) q.key: q.examples,
      };
    });
  }

  /// [_text] read on [book], off the screen's isolate when long: as
  /// e-invoices or as CSV, the way the person chose.
  Future<Import> _readOf(ImportBook book) {
    final looks = widget.book.looks;
    return widget.invoices
        ? importInvoicesApart(
            book,
            _text,
            account: _account,
            apart: looks.readInvoicesApart,
            due: looks.sliceDue(),
          )
        : importCsvApart(
            book,
            _text,
            fallback: _account,
            signs: _signs,
            reading: _untyped,
            accounts: _chosenAccounts,
            apart: looks.readApart,
            due: looks.sliceDue(),
          );
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (!mounted) return;
    if (text == null || text.trim().isEmpty) {
      showNote(context, ImportPageWords.clipboardEmpty);
      return;
    }
    if (text.length > importPasteMaxChars) {
      showNote(context, ImportPageWords.pastedTooLong);
      return;
    }
    _text = text;
    _signs = null;
    _untyped = null;
    _chosenAccounts = {};
    _askedLines = {};
    await _read();
  }

  /// Reads a file the person chooses.
  Future<void> _pickFile(ImportFiles files) async {
    final looks = widget.book.looks;
    final FileText? read;
    try {
      read = await files.readFile();
    } on Object catch (error, stack) {
      // Kept in the app's error log by looks.record (ErrorLog.record).
      looks.record(importReadingWhatWords, error, stack);
      if (mounted) {
        showNote(
          context,
          // Over the import's cap: not copied in, so not read (review 60).
          switch (looks.fileTooLarge(error)) {
            final maxBytes? => importFileTooLargeWords(maxBytes),
            null => importUnreadableFileWords,
          },
        );
      }
      return;
    }
    if (read == null || !mounted) return;
    switch (read) {
      case TextUnreadable():
        showNote(context, importUnreadableFileWords);
      case TextRead(:final text):
        _text = text;
        _signs = null;
        _untyped = null;
        _chosenAccounts = {};
        _askedLines = {};
        await _read();
    }
  }

  Future<void> _pickAccount() async {
    final picked = await widget.book.looks.pickAccount(
      context,
      title: widget.invoices
          ? ImportPageWords.payFromAsk
          : ImportPageWords.fallbackTo,
      selected: _account,
      // Invoices are in NT$: only accounts in it can pay them.
      among: [
        for (final a in widget.book.reads.openAccounts)
          if (!widget.invoices || a.currency == homeCode) a,
      ],
    );
    if (picked == null || !mounted) return;
    _account = picked;
    // The same lines, on another account: every decision kept (R110-7).
    await _read(keepDecided: true);
  }

  /// The account [id]: one the import adds first, as the book has it not
  /// yet, so a line of it shows in its currency and by its name (review
  /// 121, R121-5); else the book's.
  Account _accountOf(String id) {
    for (final a in _found?.accounts ?? const <Account>[]) {
      if (a.id == id) return a;
    }
    return _book.account(id);
  }

  /// What is ticked of what was read.
  Import? get _chosen {
    // Each line the person decides on read the way chosen (D147).
    final found = _found?.readOtherWay(_otherWayIn(_found!));
    if (found == null) return null;
    return found.only({
      for (var i = 0; i < found.entries.length; i++)
        if (!_left.contains(found.lineOf(i))) i,
    });
  }

  Future<void> _add() async {
    final chosen = _chosen;
    if (chosen == null || chosen.entries.isEmpty && chosen.marking.isEmpty) {
      return;
    }
    // Asked first only when it adds so many accounts and categories that
    // a file read wrong is likelier, each of them to remove one by one
    // after; any other import is told with 復原 (D82).
    if (chosen.addsMany &&
        !await confirm(
          context,
          importManyAddedAsk(chosen.accounts.length, chosen.categories.length),
          importManyAddedYes,
        )) {
      return;
    }
    if (!mounted) return;
    // What the ledger refuses, such as a sale of shares not held by then,
    // is said here and nothing is added.
    late final void Function() undo;
    // The marks the book took: one gone or marked meanwhile is not
    // (review 97, R97-5).
    var marked = 0;
    if (!widget.book.looks.refusalShown(
      context,
      () => undo = addImport(
        widget.book.reads,
        chosen,
        marked: (count) => marked = count,
      ),
    )) {
      return;
    }
    // Told with 復原, which takes the import back, not asked first (D82).
    if (chosen.entries.isEmpty && marked == 0) {
      // Nothing changed: said so, with no 復原 that would do nothing
      // (review 100, R100-7).
      showNote(context, importNothingMarkedWords);
    } else {
      showUndo(context, importDoneWords(chosen.entries.length, marked), undo);
    }
    Navigator.of(context).pop();
  }

  /// Whether the entry at [index] is booked by 匯入: shown as what
  /// [_chosen] keeps, so a refund whose purchase of the file is left out
  /// never shows ticked, after a re-read or a flip of the file's signs
  /// too (review 100, R100-2).
  bool _ticked(int index) {
    final ids = _tickedIds ??= {
      for (final e in _chosen?.entries ?? const <Entry>[]) e.id,
    };
    return ids.contains(_found!.entries[index].id);
  }

  /// The ids [_chosen] keeps, worked out once a build: every change of
  /// what is ticked goes through [setState], which drops them.
  Set<String>? _tickedIds;

  @override
  void setState(VoidCallback fn) {
    _tickedIds = null;
    super.setState(fn);
  }

  /// Ticks the entry at [index], or unticks it, as shown. A purchase of
  /// the file unticked unticks its refunds in the file; a refund ticked
  /// ticks its purchase: one is not booked without the other (review 91,
  /// R91-4).
  void _toggle(int index) {
    final ticked = _ticked(index);
    setState(() {
      final found = _found!;
      final line = found.lineOf(index);
      _leftAsDoubtful.remove(line);
      _decided.add(line);
      if (ticked) {
        _left.add(line);
        for (final refund in found.refundsOfPlace(index)) {
          _left.add(found.lineOf(refund));
        }
      } else {
        _left.remove(line);
        if (found.purchaseOfPlace(index) case final purchase?) {
          _left.remove(found.lineOf(purchase));
        }
      }
    });
  }

  /// Books the line of [id] the other way, and ticks it (D147).
  void _flipLine(String id, int index) => setState(() {
    final line = _found!.lineOf(index);
    if (!_otherWay.remove(line)) _otherWay.add(line);
    _decided.add(line);
    _left.remove(line);
    _leftAsDoubtful.remove(line);
  });

  void _skipped(Import found) => showSkippedLines(context, found, _color);

  /// Whether [found] waits for the person, nothing read yet: a file with
  /// no 類型 not yet told what its positive amounts are (D155), or a name
  /// of more than one account not yet told which (COR-01).
  static bool _waiting(Import found) =>
      found.untyped && found.reading == null || found.asking.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final found = _found;
    final title = widget.invoices
        ? ImportPageWords.importInvoices
        : ImportPageWords.importCsv;
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.s5),
              child: CenterHeader(
                title,
                onBack: () => Navigator.of(context).pop(),
              ),
            ),
            Expanded(child: found == null ? _start() : _preview(found)),
            if (found != null) _bottom(),
          ],
        ),
      ),
    );
  }

  /// Before anything is read: 貼上 and 選檔案, an example and a line.
  Widget _start() {
    final files = widget.book.reads.files;
    final color = _color;
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        Space.s5,
        Space.s1,
        Space.s5,
        Space.s6,
      ),
      children: [
        CardGrid([
          _BigChoice(
            glyph: Glyph.clipboard,
            label: ImportPageWords.paste,
            color: color,
            onTap: _paste,
          ),
          if (files != null)
            _BigChoice(
              glyph: Glyph.records,
              label: ImportPageWords.pickFile,
              color: color,
              onTap: () => _pickFile(files),
            ),
        ]),
        const RuleHead(ImportPageWords.example),
        Container(
          padding: const EdgeInsets.all(Space.s4),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(Radii.large),
          ),
          child: Text(
            widget.invoices
                ? ImportPageWords.invoiceExample
                : ImportPageWords.csvExample,
            style: const TextStyle(fontSize: TextSize.small, height: 1.5),
          ),
        ),
        const SizedBox(height: Space.s3),
        Text(
          widget.invoices ? importInvoicesHint : importCsvHint,
          style: mutedSmall,
        ),
      ],
    );
  }

  /// What was read: the main card, the account, what will be added, and
  /// each entry under its day, the latest first.
  Widget _preview(Import found) {
    final chosen = _chosen!;
    final shown = found.readOtherWay(_otherWayIn(found));
    final days = groupByDay(
      shown.entries.indexed,
      (indexed) => indexed.$2.date,
    ).entries.toList()..sort((a, b) => b.key.compareTo(a.key));
    final added = [
      for (final a in chosen.accounts) a.name,
      for (final c in chosen.categories) c.name,
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        Space.s5,
        Space.s1,
        Space.s5,
        Space.s6,
      ),
      children: [
        _summary(found, chosen.totals((id) => _accountOf(id).currency)),
        // Nothing new read: why, and the way to read something else.
        if (!_waiting(found) && found.entries.isEmpty && found.marking.isEmpty)
          _readAgain(found),
        // A file with no 類型 column: what its positive amounts are, asked
        // first (D155); once said, a tap reads it the other way.
        if (found.untyped) _untypedChoice(found),
        // A name of more than one account: which, asked first (COR-01);
        // once said, what was chosen, to choose again.
        if (found.asking.isNotEmpty || _chosenAccounts.isNotEmpty)
          ImportAccountChoices(
            asking: found.asking,
            chosen: _chosenAccounts,
            accounts: _book.accounts,
            added: [
              ...found.accounts,
              for (final q in found.asking) ...q.among,
            ],
            examples: _askedLines,
            // The questions shown are of the file last read: none taken
            // while another is read (review 118, R118-5).
            enabled: _shownWith?.text == _text,
            onChoose: (key, id) {
              if (_shownWith?.text != _text) return;
              // A map anew, the read shown keeping its own (_shownWith).
              _chosenAccounts = {
                for (final MapEntry(key: k, value: v)
                    in _chosenAccounts.entries)
                  if (k != key) k: v,
                key: ?id,
              };
              _read(keepLeft: true);
            },
          ),
        // A caption under the card: how the file's 支出 were read (D139).
        // A tap reads them the other way and reads the file again.
        if (found.signsWords case final s?)
          SpendingSignsCaption(
            found.signs,
            s,
            color: _color,
            onFlip: () {
              _signs = found.signs.flipped;
              _read(keepLeft: true);
            },
          ),
        const SizedBox(height: Space.s2),
        _accountChoice(),
        if (added.isNotEmpty) _added(chosen, added),
        for (final MapEntry(key: day, value: group) in days) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Space.s2,
              Space.s4,
              Space.s2,
              Space.s2,
            ),
            child: Text(
              formatMEd(day),
              style: const TextStyle(
                fontSize: TextSize.body,
                fontWeight: FontWeight.w700,
                color: AppColors.muted,
              ),
            ),
          ),
          QuoteBoard([
            for (final (i, e) in group)
              if (found.doubtful[e.id] case final doubt?)
                _doubtfulRow(e, i, doubt.reason, flips: doubt.other != null)
              else
                _row(e, i),
          ]),
        ],
      ],
    );
  }

  /// The accounts and categories [chosen] adds, by their [names]; when
  /// so many a file read wrong is likelier (one naming a new account and
  /// category on every line), said above them.
  Widget _added(Import chosen, List<String> names) => Padding(
    padding: const EdgeInsets.only(top: Space.s2),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (chosen.addsMany) ...[
          Text(
            importManyAddedWords(
              chosen.accounts.length,
              chosen.categories.length,
            ),
            style: const TextStyle(
              fontSize: TextSize.small,
              fontWeight: FontWeight.w700,
              color: AppColors.negative,
            ),
          ),
          const SizedBox(height: Space.s2),
        ],
        AddedNames(names, tint: _invoiceColor),
      ],
    ),
  );

  /// What was read holds nothing to add: the one reason when there is
  /// one, else where the reasons are, and 重新貼上 and 重新選檔案.
  Widget _readAgain(Import found) {
    final files = widget.book.reads.files;
    final color = deepOf(_color);
    Widget again(String label, VoidCallback onTap) => TextButton(
      onPressed: onTap,
      style: wordButton(color, minimumSize: Size(0, Controls.button)),
      child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
    );
    return Padding(
      padding: const EdgeInsets.only(top: Space.s2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            found.problems.length == 1
                ? found.problems.single
                : ImportPageWords.nothingRead,
            style: mutedSmall,
          ),
          Wrap(
            spacing: Space.s2,
            children: [
              again(ImportPageWords.pasteAgain, _paste),
              if (files != null)
                again(ImportPageWords.pickAgain, () => _pickFile(files)),
            ],
          ),
        ],
      ),
    );
  }

  /// 讀到: how many entries, what they change the book by in each
  /// currency ([Import.totals]), and the lines skipped.
  Widget _summary(Import found, Map<String, int> totals) {
    final color = _color;
    return ColorCard(
      color: color,
      amount: 0.22,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ImportPageWords.read,
                  style: TextStyle(
                    fontSize: TextSize.small,
                    fontWeight: FontWeight.w700,
                    color: deepOf(color),
                  ),
                ),
                Text(
                  _waiting(found)
                      ? importUntypedWaitingWords(found.waiting)
                      : countOf(found.entries.length, CountUnit.entries),
                  style: const TextStyle(
                    fontSize: TextSize.figure,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (!_waiting(found))
                  Text(
                    ImportPageWords.totals([
                      for (final MapEntry(:key, :value) in totals.entries)
                        key == homeCode
                            ? widget.book.moneySigned(value)
                            : widget.book.orDots(
                                '${value < 0 ? '−' : '+'}'
                                '${amountIn(value.abs(), key)}',
                              ),
                    ]),
                    style: TextStyle(
                      fontSize: TextSize.body,
                      color: deepOf(color),
                    ),
                  ),
              ],
            ),
          ),
          if (found.skipped > 0)
            TextButton(
              onPressed: () => _skipped(found),
              style: wordButton(
                deepOf(color),
                minimumSize: Size(0, Controls.button),
              ),
              child: Text(
                ImportPageWords.skipped(found.skipped),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
        ],
      ),
    );
  }

  /// The account entries without one are booked to, or invoices paid
  /// from.
  Widget _accountChoice() {
    return ColorCard(
      color: AppColors.accent,
      amount: 0.1,
      radius: Radii.large,
      onTap: _pickAccount,
      label: widget.invoices
          ? ImportPageWords.payFrom
          : ImportPageWords.fallback,
      padding: const EdgeInsets.symmetric(
        horizontal: Space.s4,
        vertical: Space.s4,
      ),
      child: Row(
        children: [
          const GlyphIcon(Glyph.wallet, size: 20, color: AppColors.accent),
          const SizedBox(width: Space.s2),
          Text(
            widget.invoices
                ? ImportPageWords.payFrom
                : ImportPageWords.fallbackTo,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const Spacer(),
          Text(
            '${_book.account(_account).name} ›',
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: AppColors.accent,
            ),
          ),
        ],
      ),
    );
  }

  /// A line the person decides on (D147): it says why, and a tick books
  /// it as shown: income at first, spending once changed below it. One
  /// the book would refuse as spending ([flips] false) offers no change.
  Widget _doubtfulRow(Entry e, int i, String reason, {required bool flips}) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          _row(e, i, reason: reason),
          if (flips)
            SmallLink(
              importReadAsWords(spending: e.type == EntryType.income),
              () => _flipLine(e.id, i),
            ),
        ],
      );

  Widget _row(Entry e, int i, {String? reason}) {
    final looks = widget.book.looks;
    final ticked = _ticked(i);
    // Its category, and whether its worth at home is an estimate (D123).
    final detail = [
      ?reason,
      if (e.category.isNotEmpty) e.category,
      if (_found?.estimated[e.id] case final found?)
        importEstimatedWords(found, oldBoard: looks.boardTooOld),
    ];
    return QuoteRow(
      onTap: () => _toggle(i),
      lead: TickSwitch(
        value: ticked,
        color: _color,
        label: e.title,
        onChanged: (_) => _toggle(i),
      ),
      title: [
        if (e.holding != null) e.holding!,
        if (e.to != null)
          ImportPageWords.transferTo(_accountOf(e.to!).name)
        else if (e.merchant.isNotEmpty)
          e.merchant
        else
          e.title,
      ].join(' · '),
      detail: detail.isEmpty ? null : detail.join(' · '),
      trailing: RowFigure(
        looks.entryAmount(e, currency: _accountOf(e.account).currency),
        spoken: looks.entrySpoken(e, currency: _accountOf(e.account).currency),
        color: ticked ? looks.entryTone(e) : AppColors.hint,
      ),
    );
  }

  /// The question of a file with no 類型 column (D155), or, answered,
  /// what it was read as and the offer to read it the other way: each
  /// reads the file again, through the one matching of its lines.
  Widget _untypedChoice(Import found) {
    final reading = found.reading;
    // The unticked lines kept, the same lines read the other way, as the
    // D139 flip keeps them (review 110, R110-3).
    Future<void> read(UntypedReading as) async {
      _untyped = as;
      await _read(keepLeft: true);
      if (mounted) _readFocus.requestFocus();
    }

    const style = TextStyle(
      fontSize: TextSize.body,
      fontWeight: FontWeight.w700,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: Space.s2),
        // The question a heading; once answered, what was read is said
        // as it changes (review 110, R110-5).
        if (reading == null)
          Semantics(
            header: true,
            child: const Text(importUntypedQuestionWords, style: style),
          )
        else
          Focus(
            focusNode: _readFocus,
            child: Semantics(
              liveRegion: true,
              child: Text(importUntypedReadWords(reading), style: style),
            ),
          ),
        // Read as spending, a file mostly of negative amounts: likely
        // the other way round (review 110, R110-6).
        if (reading == UntypedReading.spending && found.untypedMostlyNegative)
          Text(
            importUntypedCautionWords,
            style: TextStyle(fontSize: TextSize.small, color: deepOf(_color)),
          ),
        if (reading == null)
          Wrap(
            children: [
              for (final answer in UntypedReading.values)
                SmallLink(importUntypedAnswerWords(answer), () => read(answer)),
            ],
          )
        else
          SmallLink(
            importUntypedOtherWords(reading),
            () => read(
              reading == UntypedReading.income
                  ? UntypedReading.spending
                  : UntypedReading.income,
            ),
          ),
      ],
    );
  }

  Widget _bottom() {
    final chosen = _chosen;
    final count = chosen?.entries.length ?? 0;
    final marked = chosen?.marking.length ?? 0;
    // Nothing is imported before a file with no 類型 says what its
    // positive amounts are (D155), nor before each name of more than one
    // account is said (COR-01).
    final found = _found;
    final asking = found != null && _waiting(found);
    return Container(
      color: AppColors.paper,
      padding: const EdgeInsets.fromLTRB(
        Space.s5,
        Space.s2,
        Space.s5,
        Space.s4,
      ),
      child: PanelButton(
        asking
            ? found.asking.isNotEmpty
                  ? importAccountFirstWords
                  : importUntypedFirstWords
            : count > 0
            ? ImportPageWords.importCount(countOf(count, CountUnit.entries))
            : marked > 0
            ? importMarkOnlyWords(marked)
            : ImportPageWords.noneTicked,
        color: asking || count == 0 && marked == 0 ? null : _color,
        // A line left out may still be an answer to keep (R88-1, R94-2).
        onTap: asking || count == 0 && marked == 0 ? null : _add,
      ),
    );
  }
}

/// 貼上 or 選檔案: a big square in the import's colour.
class _BigChoice extends StatelessWidget {
  const _BigChoice({
    required this.glyph,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final Glyph glyph;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ColorCard(
    color: color,
    onTap: onTap,
    label: label,
    padding: const EdgeInsets.symmetric(vertical: Space.s6),
    child: Column(
      children: [
        SquareIcon(glyph, color, size: IconTile.hero),
        const SizedBox(height: Space.s3),
        Text(
          label,
          style: TextStyle(
            fontSize: TextSize.heading,
            fontWeight: FontWeight.w800,
            color: deepOf(color),
          ),
        ),
      ],
    ),
  );
}
