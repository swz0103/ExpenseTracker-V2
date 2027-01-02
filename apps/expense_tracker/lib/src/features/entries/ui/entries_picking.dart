import 'dart:async';

import 'package:design/design_system.dart';
import 'package:design/haptics.dart';
import 'package:design/keyboard.dart';
import 'package:design/motion.dart';
import 'package:flutter/material.dart';

import '../../../core/ledger/ledger.dart';
import '../../../core/messages/record_menu_messages.dart';
import '../../../core/navigation/nav.dart';
import '../../../core/widgets/entry_tile.dart';
import '../../../core/widgets/pickers.dart';
import 'entry_menu.dart';
import 'pick_bar.dart';

/// Entries of 紀錄 changed without opening them: one from the menu a long
/// press opens, or many picked together, each change made at once and said.
mixin EntriesPicking<T extends StatefulWidget> on State<T> {
  Ledger get book;

  Nav get nav;

  /// The entries picked for a change at once; a long press starts it.
  final _picked = <String>{};

  /// The row the picking started on, while it does, and where it is.
  String? _startedOn;
  final _startedAt = GlobalKey();

  /// Starts picking with [e], from its menu: its row stays in sight, which
  /// the bar at the foot would cover were it the lowest.
  void _start(Entry e) {
    letKeyboardGo();
    _startedOn = e.id;
    _toggle(e);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _startedOn = null;
      final row = _startedAt.currentContext;
      if (row == null || !row.mounted) return;
      unawaited(
        Scrollable.ensureVisible(
          row,
          duration: Motion.of(row, Motion.short4),
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        ),
      );
    });
  }

  void _toggle(Entry e) {
    Haptics.selection();
    setState(() {
      if (!_picked.remove(e.id)) _picked.add(e.id);
    });
  }

  /// The picked entries still in the ledger, each looked up by its id.
  List<Entry> get _pickedEntries => [
    for (final id in _picked) ?book.entries.byId(id),
  ];

  /// Ends the picking, and the words of how many of [total] entries a
  /// change of [what] reached.
  String _done(String what, int changed, int total) {
    setState(_picked.clear);
    return RecordMenuWords.done(what, changed, total);
  }

  /// Puts [picked] under a category chosen: those picked, or the one a
  /// long press opened the menu of.
  Future<void> _pickCategory(List<Entry> picked) async {
    final income = picked.every((e) => e.type == EntryType.income);
    final name = await pickOption<String>(
      context,
      title: RecordMenuWords.whichCategory,
      selected: null,
      options: categoryOptions(book, income: income),
    );
    if (name == null || !mounted) return;
    final (:changed, :undo) = book.entryCommands.recategorize(picked, name);
    final done = _done(RecordMenuWords.changeCategory, changed, picked.length);
    if (changed == 0) return showNote(context, done);
    showUndo(context, done, undo);
  }

  /// Moves [picked] to an account chosen, as [_pickCategory].
  Future<void> _pickAccount(List<Entry> picked) async {
    final options = accountOptions(
      book,
      where: (a) => book.entryCommands.movesToAccount(picked, a.id),
    );
    if (options.isEmpty) {
      return showNote(context, RecordMenuWords.noAccountFits);
    }
    final id = await pickOption<String>(
      context,
      title: RecordMenuWords.whichAccount,
      selected: null,
      columns: 3,
      options: options,
    );
    if (id == null || !mounted) return;
    final (:changed, :undo) = book.entryCommands.moveToAccount(picked, id);
    final done = _done(RecordMenuWords.changeAccount, changed, picked.length);
    if (changed == 0) return showNote(context, done);
    showUndo(context, done, undo);
  }

  /// Deletes every picked entry as one change, with one way back for all
  /// of them. When the ledger refuses (a later sale would be short of
  /// shares) nothing is taken, the ledger says why, and the picks stay.
  void _removePicked() {
    final picked = _pickedEntries;
    if (picked.isEmpty) {
      setState(_picked.clear);
      return;
    }
    if (deleteEntries(context, book, picked).isEmpty) return;
    setState(_picked.clear);
  }

  /// The bar under the entries with what to do with those picked; null
  /// while none are.
  Widget? pickBar() => _picked.isEmpty
      ? null
      : PickBar(
          count: _picked.length,
          onCategory: () => _pickCategory(_pickedEntries),
          onAccount: () => _pickAccount(_pickedEntries),
          onRemove: _removePicked,
          onCancel: endPicking!,
        );

  /// Lets go of those picked; null while none are.
  VoidCallback? get endPicking =>
      _picked.isEmpty ? null : () => setState(_picked.clear);

  /// One of a day's entries, a slice of the day's card: a tap opens it,
  /// or, while some are picked, picks it.
  Widget entryLine(
    Entry e, {
    required bool merge,
    required bool first,
    required bool last,
  }) {
    final line = (above: !first, below: !last);
    if (_picked.isNotEmpty) {
      return KeyedSubtree(
        key: e.id == _startedOn ? _startedAt : null,
        child: EntryTile(
          ledger: book,
          entry: e,
          divider: !last,
          merge: merge,
          line: line,
          picked: _picked.contains(e.id),
          onTap: () => _toggle(e),
        ),
      );
    }
    return EntryRow(
      ledger: book,
      entry: e,
      divider: !last,
      merge: merge,
      line: line,
      onOpen: nav.showEntry,
      onLongPress: (at) => _menu(e, at),
    );
  }

  /// The quick menu of [e] where it was long pressed, [at].
  void _menu(Entry e, Offset at) {
    Haptics.medium();
    final change = nav.changeEntry;
    final plain = e.type == EntryType.expense || e.type == EntryType.income;
    unawaited(
      showDotsMenu(
        context,
        at,
        entryMenu(
          onCategory: plain ? () => _pickCategory([e]) : null,
          onAccount: plain ? () => _pickAccount([e]) : null,
          onDate: change == null ? null : () => change(e, ComposeStart.date),
          onLend: change == null || !canLend(book.accounts, e)
              ? null
              : () => change(e, ComposeStart.lend),
          onPick: () => _start(e),
          onDelete: () => deleteEntries(context, book, [e]),
        ),
      ),
    );
  }
}
