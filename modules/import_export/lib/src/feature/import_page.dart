import 'package:design/design_system.dart';
import 'package:design/dialogs.dart' show confirm;
import 'package:design/display/amount.dart';
import 'package:design/display/date.dart';
import 'package:design/glyphs.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';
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
import 'import_days.dart';
import 'import_looks.dart';
import 'import_read_notes.dart';
import 'import_start.dart';
import 'import_steps.dart';
import 'import_tiles.dart';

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

/// 匯入, in three steps told at its top. 選檔案: an example, and 選檔案 and
/// 貼上. 核對: what is asked of the file first, else a tile each for how
/// many were read, how many lines were left out, the account for lines
/// with none and what will be added, then the lines day by day, the
/// latest day open, and 匯入 N 筆 fixed at the bottom.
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

  /// The days read, by whether their lines are shown: the latest day and
  /// any with a line to decide on (D147) at first, then as the person
  /// leaves them, a reading of the file another way too.
  final _opened = <DateTime, bool>{};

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
      DateTime? latest;
      for (final e in found.entries) {
        if (latest == null || e.date.isAfter(latest)) latest = e.date;
        if (found.doubtful.containsKey(e.id)) _opened[e.date] ??= true;
      }
      if (latest != null) _opened[latest] ??= true;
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
    await _readNew(text);
  }

  /// Reads [text], pasted or of a file, with nothing answered of it yet.
  Future<void> _readNew(String text) {
    _text = text;
    _signs = null;
    _untyped = null;
    _chosenAccounts = {};
    _askedLines = {};
    _opened.clear();
    return _read();
  }

  /// Reads a file the person chooses; null where the book has none to.
  VoidCallback? get _pick => switch (widget.book.reads.files) {
    final files? => () => _pickFile(files),
    null => null,
  };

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
        await _readNew(text);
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
            Expanded(
              child: found == null
                  ? ImportStart(
                      invoices: widget.invoices,
                      color: _color,
                      onPaste: _paste,
                      onPickFile: _pick,
                    )
                  : _list([
                      if (_waiting(found))
                        for (final part in _asked(found)) () => part
                      else if (_empty(found))
                        for (final part in _nothing(found)) () => part
                      else ...[
                        for (final part in _told(found)) () => part,
                        ..._days(found),
                      ],
                    ]),
            ),
            // Nothing is imported before a file with no 類型 says what its
            // positive amounts are (D155), nor before each name of more
            // than one account is said (COR-01).
            if (found != null && !_waiting(found) && !_empty(found)) _bottom(),
          ],
        ),
      ),
    );
  }

  /// The page's [parts], each built as it comes on screen: a file may
  /// hold thousands of lines.
  static Widget _list(List<Widget Function()> parts) => ListView.builder(
    padding: importPadding,
    itemCount: parts.length,
    itemBuilder: (_, i) => parts[i](),
  );

  /// Whether nothing of [found] can be added or marked.
  static bool _empty(Import found) =>
      found.entries.isEmpty && found.marking.isEmpty;

  /// What the person says before the file is read: what its positive
  /// amounts are (D155), and which account a name of more than one is
  /// (COR-01).
  List<Widget> _asked(Import found) => [
    const ImportSteps(2),
    Text(importUntypedWaitingWords(found.waiting), style: mutedSmall),
    if (found.untyped && found.reading == null)
      UntypedQuestion(onAnswer: _readUntyped)
    else if (found.reading case final reading?)
      ImportTiles([_untypedTile(reading)]),
    if (found.asking.isNotEmpty || _chosenAccounts.isNotEmpty)
      _accountChoices(found),
  ];

  /// Nothing read that can be added: why, what a file looks like when it
  /// has not the columns it must, and another go. Another account is
  /// offered only where this one is why (A56, F37).
  List<Widget> _nothing(Import found) {
    final problems = found.problems;
    final why = problems.length == 1 ? problems.single : null;
    final pick = _pick;
    return [
      const ImportSteps(1),
      EmptyState(
        glyph: Glyph.records,
        color: _color,
        message: why ?? ImportPageWords.nothingRead,
      ),
      if (why == importHeaderWords) SampleTable(color: _color),
      ImportTiles([
        if (why == null && found.skipped > 0) _leftTile(found),
        if (problems.any(
          (p) => importBlamesAccount(p, _book.account(_account).name),
        ))
          _accountTile(),
      ]),
      const SizedBox(height: Space.s4),
      Row(
        children: [
          if (pick != null) ...[
            Expanded(
              child: ActionButton(
                icon: Glyph.records,
                label: ImportPageWords.pickAgain,
                onTap: pick,
                solid: true,
              ),
            ),
            const SizedBox(width: Space.s2),
          ],
          Expanded(
            child: ActionButton(
              icon: Glyph.clipboard,
              label: ImportPageWords.pasteAgain,
              onTap: _paste,
              solid: pick == null,
            ),
          ),
        ],
      ),
    ];
  }

  /// What was read: a tile each for what is told or asked of it.
  List<Widget> _told(Import found) {
    final chosen = _chosen!;
    final caution =
        found.reading == UntypedReading.spending && found.untypedMostlyNegative;
    return [
      const ImportSteps(2),
      ImportTiles([
        _readTile(found, chosen),
        if (found.skipped > 0) _leftTile(found),
        _accountTile(),
        if (chosen.accounts.length + chosen.categories.length > 0)
          _addedTile(chosen),
        if (found.reading case final reading?) _untypedTile(reading),
        // The way the file's 支出 below zero are read (D139).
        if (found.negativeSpending && found.signs != SpendingSigns.none)
          _signsTile(found),
      ]),
      // Read as spending, a file mostly of negative amounts: likely the
      // other way round (review 110, R110-6).
      if (caution) _caution(importUntypedCautionWords),
      if (chosen.addsMany)
        _caution(
          importManyAddedWords(
            chosen.accounts.length,
            chosen.categories.length,
          ),
        ),
      if (_chosenAccounts.isNotEmpty) _accountChoices(found),
      const SizedBox(height: Space.s2),
    ];
  }

  /// The lines read, day by day, the latest first: each day's head, and
  /// its lines where it is open.
  List<Widget Function()> _days(Import found) {
    final shown = found.readOtherWay(_otherWayIn(found));
    final days = groupByDay(
      shown.entries.indexed,
      (indexed) => indexed.$2.date,
    ).entries.toList()..sort((a, b) => b.key.compareTo(a.key));
    final parts = <Widget Function()>[];
    for (final MapEntry(key: day, value: group) in days) {
      final open = _opened[day] ?? false;
      parts.add(
        () => DayHead(
          day: day,
          count: group.length,
          open: open,
          onTap: () => setState(() => _opened[day] = !open),
        ),
      );
      if (!open) continue;
      for (final (i, e) in group) {
        parts.add(() => DayLine(last: i == group.last.$1, child: _row(e, i)));
      }
    }
    return parts;
  }

  /// 讀到: how many entries, and what [chosen] of them bring in and take
  /// out; in more than one currency, what each comes to.
  Widget _readTile(Import found, Import chosen) {
    String currencyOf(String id) => _accountOf(id).currency;
    final flows = chosen.flows(currencyOf);
    final book = widget.book;
    final sums = switch (flows.entries.toList()) {
      [] => null,
      [MapEntry(key: final currency, value: final flow)] =>
        ImportPageWords.inOut(
          gained: flow.gained == 0 ? null : book.moneyIn(flow.gained, currency),
          spent: flow.spent == 0 ? null : book.moneyIn(flow.spent, currency),
        ),
      _ => [
        for (final MapEntry(:key, :value) in chosen.totals(currencyOf).entries)
          key == homeCode
              ? book.moneySigned(value)
              : book.orDots(
                  '${value < 0 ? '−' : '+'}${amountIn(value.abs(), key)}',
                ),
      ].join('、'),
    };
    final count = countOf(found.entries.length, CountUnit.entries);
    return ImportTile(
      glyph: Glyph.records,
      label: ImportPageWords.read,
      value: count,
      detail: sums,
      spoken: book.view.amountsHidden ? count : null,
    );
  }

  /// 略過: how many lines were left out; a tap says why.
  Widget _leftTile(Import found) => ImportTile(
    glyph: Glyph.info,
    label: ImportPageWords.left,
    value: ImportPageWords.lines(found.skipped),
    detail: ImportPageWords.why,
    onTap: () => showSkippedLines(context, found, _color),
  );

  /// The account entries without one are booked to, or invoices paid
  /// from.
  Widget _accountTile() => ImportTile(
    glyph: Glyph.wallet,
    label: widget.invoices ? ImportPageWords.payFrom : ImportPageWords.fallback,
    value: _book.account(_account).name,
    detail: ImportPageWords.change,
    onTap: _pickAccount,
  );

  /// 會新增: the accounts and categories [chosen] adds; a tap names each.
  Widget _addedTile(Import chosen) {
    final names = [
      for (final a in chosen.accounts) a.name,
      for (final c in chosen.categories) c.name,
    ];
    return ImportTile(
      glyph: Glyph.tag,
      label: ImportPageWords.adding,
      value: ImportPageWords.names(names.length),
      detail: names.join('、'),
      onTap: () => showAddedNames(context, names, _color),
    );
  }

  /// What the positive amounts of a file with no 類型 were said to be
  /// (D155), said as it changes (review 110, R110-5); a tap reads them
  /// the other way.
  Widget _untypedTile(UntypedReading reading) => Focus(
    focusNode: _readFocus,
    child: MergeSemantics(
      child: Semantics(
        liveRegion: true,
        child: ImportTile(
          glyph: Glyph.swap,
          label: importUntypedReadAsWords,
          value: switch (reading) {
            UntypedReading.income => Words.income,
            UntypedReading.spending => Words.expense,
          },
          detail: ImportPageWords.change,
          spoken: importUntypedReadWords(reading),
          onTap: () => _readUntyped(switch (reading) {
            UntypedReading.income => UntypedReading.spending,
            UntypedReading.spending => UntypedReading.income,
          }),
        ),
      ),
    ),
  );

  /// Reads the file with its positive amounts [as], the unticked lines
  /// kept: the same lines read the other way (review 110, R110-3).
  Future<void> _readUntyped(UntypedReading as) async {
    _untyped = as;
    await _read(keepLeft: true);
    if (mounted) _readFocus.requestFocus();
  }

  /// What the file's 支出 below zero are read as (D139); a tap reads the
  /// file again the other way.
  Widget _signsTile(Import found) => ImportTile(
    key: Keys.importFlipSigns,
    glyph: Glyph.swap,
    label: importNegativeSpendingWords,
    value: importNegativeReadWords(found.signs),
    detail: ImportPageWords.change,
    spoken: found.signsWords,
    onTap: () {
      _signs = found.signs.flipped;
      _read(keepLeft: true);
    },
  );

  Widget _caution(String words) => Padding(
    padding: const EdgeInsets.only(top: Space.s2),
    child: Text(
      words,
      style: const TextStyle(
        fontSize: TextSize.small,
        fontWeight: FontWeight.w700,
        color: AppColors.negative,
      ),
    ),
  );

  /// A name of more than one account: which, asked first (COR-01); once
  /// said, what was chosen, to choose again.
  Widget _accountChoices(Import found) => ImportAccountChoices(
    asking: found.asking,
    chosen: _chosenAccounts,
    accounts: _book.accounts,
    added: [...found.accounts, for (final q in found.asking) ...q.among],
    examples: _askedLines,
    // The questions shown are of the file last read: none taken while
    // another is read (review 118, R118-5).
    enabled: _shownWith?.text == _text,
    onChoose: (key, id) {
      if (_shownWith?.text != _text) return;
      // A map anew, the read shown keeping its own (_shownWith).
      _chosenAccounts = {
        for (final MapEntry(key: k, value: v) in _chosenAccounts.entries)
          if (k != key) k: v,
        key: ?id,
      };
      _read(keepLeft: true);
    },
  );

  /// The line of [e], at [i]. One the person decides on (D147) says why,
  /// and a tick books it as shown: income at first, spending once changed
  /// below it; one the book would refuse as spending offers no change.
  Widget _row(Entry e, int i) {
    final found = _found!;
    final looks = widget.book.looks;
    final doubt = found.doubtful[e.id];
    final currency = _accountOf(e.account).currency;
    final title = [
      if (e.holding != null) e.holding!,
      if (e.to != null)
        ImportPageWords.transferTo(_accountOf(e.to!).name)
      else if (e.merchant.isNotEmpty)
        e.merchant
      else
        e.title,
    ].join(' · ');
    return ImportRow(
      mark: looks.entryMark(widget.book.view, e),
      title: title,
      detail: e.category.isEmpty || e.category == title
          ? _accountOf(e.account).name
          : e.category,
      amount: looks.entryAmount(e, currency: currency),
      spoken: looks.entrySpoken(e, currency: currency),
      tone: looks.entryTone(e),
      ticked: _ticked(i),
      onTap: () => _toggle(i),
      notes: [
        ?doubt?.reason,
        // Whether its worth at home is an estimate (D123).
        if (found.estimated[e.id] case final how?)
          importEstimatedWords(how, oldBoard: looks.boardTooOld),
      ],
      change: doubt?.other == null
          ? null
          : (
              importReadAsWords(spending: e.type == EntryType.income),
              () => _flipLine(e.id, i),
            ),
    );
  }

  Widget _bottom() {
    final chosen = _chosen;
    final count = chosen?.entries.length ?? 0;
    final marked = chosen?.marking.length ?? 0;
    final none = count == 0 && marked == 0;
    return Container(
      color: AppColors.paper,
      padding: const EdgeInsets.fromLTRB(
        Space.s5,
        Space.s2,
        Space.s5,
        Space.s4,
      ),
      child: PanelButton(
        count > 0
            ? ImportPageWords.importCount(countOf(count, CountUnit.entries))
            : marked > 0
            ? importMarkOnlyWords(marked)
            : ImportPageWords.noneTicked,
        color: none ? null : AppColors.accent,
        // A line left out may still be an answer to keep (R88-1, R94-2).
        onTap: none ? null : _add,
      ),
    );
  }
}
