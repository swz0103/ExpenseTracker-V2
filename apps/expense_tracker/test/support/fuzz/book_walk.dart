// Exception to file length: one command of each kind the screens give,
// each a few lines: what a walk does is read in one place.
import 'dart:math';

import 'package:core/app_core.dart' show FixedClock;
import 'package:core/money/price.dart' show timesPrice;
import 'package:core/time/calendar_day.dart' show BusinessDate;
import 'package:expense_tracker/src/core/ledger/ledger.dart';

import '../state_fingerprint.dart';

/// Random commands of every kind the screens give, on a book in use: each
/// [step] one of them, and now and then an undo offered earlier, pressed
/// late. What was done is in [log], for a failure to tell.
final class BookWalk {
  BookWalk(this._l, this._clock, int seed) : _r = Random(seed);

  final Ledger _l;
  final FixedClock _clock;
  final Random _r;

  final log = <String>[];

  /// How many undos were pressed.
  var undone = 0;
  final _undos = <(String, void Function())>[];

  /// Each command beside how often it comes, of the sum of all.
  late final List<(int, void Function())> _commands = [
    (5, _spend),
    (1, _spendAbroad),
    (1, _earn),
    (2, _bookedByItself),
    (3, _transfer),
    (1, _share),
    (2, _refund),
    (1, _buy),
    (1, _sell),
    (1, _dividend),
    (5, _edit),
    (3, _remove),
    (1, _removeSome),
    (2, _bringBack),
    (1, _discard),
    (1, _renameTag),
    (1, _renameMerchant),
    (1, _recategorize),
    (1, _moveToAccount),
    (1, _renameCategory),
    (1, _mergeCategory),
    (1, _addCategory),
    (1, _archiveCategory),
    (1, _setBudget),
    (1, _dropBudget),
    (2, _saveRecurring),
    (1, _bookRecurring),
    (1, _changeAccount),
    (1, _addOrRemoveAccount),
    (1, _goal),
    (1, _import),
    (1, _passDays),
    (1, _capture),
    (1, _draft),
  ];
  late final _sum = _commands.fold(0, (sum, c) => sum + c.$1);

  void step() {
    var at = _r.nextInt(_sum);
    final (_, command) = _commands.firstWhere((c) => (at -= c.$1) < 0);
    _try(command);
    if (_undos.isEmpty || _r.nextInt(5) > 0) return;
    final late = _r.nextBool() ? _undos.length - 1 : _r.nextInt(_undos.length);
    final (what, undo) = _undos.removeAt(late);
    log.add('undo: $what');
    _try(undo);
    undone++;
  }

  /// Runs [command]; one the write rules refuse is a refusal the screens
  /// tell, and anything else thrown fails the walk.
  void _try(void Function() command) {
    try {
      command();
    } on RecordRefused catch (e) {
      log.add('refused: ${e.issues}');
    }
  }

  /// Notes [what] was done; [undo] is pressed later, if ever.
  void _did(String what, [void Function()? undo]) {
    log.add(what);
    if (undo != null) _undos.add((what, undo));
  }

  T _of<T>(List<T> choices) => choices[_r.nextInt(choices.length)];

  /// A day of the last hundred, one in six of the next four weeks.
  DateTime _day() => _l.today.add(
    Duration(days: (_r.nextInt(6) == 0 ? 30 : 0) - _r.nextInt(100)),
  );

  String _category({bool income = false}) =>
      _of(_l.categories.forEntries(income: income)).name;

  String _account(Set<AccountKind> kinds) => _of([
    for (final a in _l.accounts.all)
      if (!a.archived && a.currency == 'TWD' && kinds.contains(a.kind)) a.id,
  ]);

  /// Runs [change] on an entry of the book, if it holds any.
  void _onEntry(void Function(Entry) change, {bool Function(Entry)? where}) {
    final entries = [
      for (final e in _l.entries.all)
        if (where == null || where(e)) e,
    ];
    if (entries.isNotEmpty) change(_of(entries));
  }

  List<Entry> _some(int count) => [
    for (var i = 0; i < count && _l.entries.all.isNotEmpty; i++)
      _of(_l.entries.all),
  ];

  void _add(Entry e) {
    _l.entryCommands.add(
      e,
      receipt: _r.nextInt(12) == 0 ? '${e.id}.jpg' : null,
    );
    _did('add ${show(e)}');
  }

  void _spend() {
    final account = _account({
      AccountKind.bank,
      AccountKind.cash,
      AccountKind.card,
    });
    final onCard = _l.account(account).kind == AccountKind.card;
    final amount = 40 + _r.nextInt(1500);
    final category = _category(), other = _category();
    final split = category != other && _r.nextInt(4) == 0;
    _add(
      entryOf(
        _l.newId(),
        _day(),
        EntryType.expense,
        amount,
        account,
        category: category,
        merchant: _of(shops),
        tags: [if (_r.nextInt(3) == 0) _of(tagsPool)],
        installments: onCard && _r.nextInt(3) == 0 ? _of([3, 6, 12]) : 0,
        parts: [
          if (split) ...[(category, 30), (other, amount - 30)],
        ],
      ),
    );
  }

  void _spendAbroad() {
    final amount = 100 + _r.nextInt(9000);
    _add(
      entryOf(
        _l.newId(),
        _day(),
        EntryType.expense,
        amount,
        _of(['usd', 'jpy']),
        category: _category(),
        home: amount ~/ 3 + 1,
      ),
    );
  }

  void _earn() => _add(
    entryOf(
      _l.newId(),
      _day(),
      EntryType.income,
      1 + _r.nextInt(50000),
      _account({AccountKind.bank, AccountKind.cash}),
      category: _category(income: true),
    ),
  );

  /// What the app books itself, under the name it always uses, whatever
  /// the book calls that category now.
  void _bookedByItself() {
    final income = _r.nextInt(3) == 0;
    _add(
      entryOf(
        _l.newId(),
        _day(),
        income ? EntryType.income : EntryType.expense,
        1 + _r.nextInt(900),
        'bank',
        category: income ? otherIncomeCategory : feeCategory,
      ),
    );
  }

  void _transfer() {
    final amount = 1 + _r.nextInt(4000);
    final person = _of(['recv', 'ana']);
    final (from, to, received) = _of([
      ('bank', 'usd', amount * 100 ~/ 32 + 1),
      ('usd', 'bank', amount ~/ 3 + 1),
      ('bank', _of(['card', 'card2']), null),
      (_of(['bank', 'cash']), person, null),
      (person, 'bank', null),
      ('bank', 'loan', null),
    ]);
    final loan = to == 'loan';
    _add(
      Entry(
        id: _l.newId(),
        date: _day(),
        type: EntryType.transfer,
        amount: amount,
        account: from,
        to: to,
        category: transferCategory,
        received: received,
        fee: loan
            ? 120
            : from == 'bank'
            ? _of([0, 15])
            : 0,
        feeAs: loan ? _category() : null,
        loanPeriod: loan && _r.nextBool() ? 1 + _r.nextInt(20) : null,
      ),
    );
  }

  /// A dinner paid whole, part of it owed by another.
  void _share() {
    final date = _day(), group = _l.newId();
    _l.entryCommands.save([
      Entry(
        id: _l.newId(),
        date: date,
        type: EntryType.expense,
        amount: 300,
        account: 'cash',
        category: _category(),
        group: group,
      ),
      Entry(
        id: _l.newId(),
        date: date,
        type: EntryType.transfer,
        amount: 200,
        account: 'cash',
        to: _of(['recv', 'ana']),
        category: transferCategory,
        group: group,
      ),
    ]);
    _did('share $group');
  }

  void _refund() => _onEntry(
    where: (e) => e.type == EntryType.expense && !e.date.isAfter(_l.today),
    (e) {
      final earlier = _l.entries.refundsOf(e.id);
      final left = e.amount - earlier.fold<int>(0, (sum, r) => sum + r.amount);
      if (left <= 0) return;
      final amount = _r.nextBool() ? left : 1 + _r.nextInt(left);
      final share = refundShare(e, amount, earlier: earlier);
      _add(
        Entry(
          id: _l.newId(),
          date: e.date.add(Duration(days: _r.nextInt(20))),
          type: EntryType.income,
          amount: amount,
          account: e.account,
          category: share.category,
          parts: share.parts,
          tags: share.tags,
          home: share.home,
          refundOf: e.id,
        ),
      );
    },
  );

  /// Shares at a price to the cent, which the dollars they come to seldom
  /// tell.
  void _buy() {
    final shares = 1 + _r.nextInt(900);
    final price = (1000 + _r.nextInt(9000)) / 100;
    _add(
      Entry(
        id: _l.newId(),
        date: _l.today.subtract(Duration(days: _r.nextInt(90))),
        type: EntryType.buy,
        amount: timesPrice(shares, price),
        account: 'bank',
        holding: _of(['2330', '0050', '2412']),
        shares: shares,
        price: price,
        fee: 20,
        category: investmentCategory,
      ),
    );
  }

  void _sell() => _ofHeld(
    (h) => entryOf(
      _l.newId(),
      _l.today.subtract(Duration(days: _r.nextInt(30))),
      EntryType.sell,
      900 * (1 + _r.nextInt(50)),
      'bank',
      holding: h.code,
      shares: 1 + _r.nextInt(h.shares),
      fee: 20,
      tax: 3,
      category: investmentCategory,
      average: _r.nextBool(),
    ),
  );

  void _dividend() => _ofHeld((h) {
    final inShares = _r.nextInt(3) == 0;
    return entryOf(
      _l.newId(),
      _l.today.subtract(Duration(days: _r.nextInt(30))),
      EntryType.dividend,
      inShares ? 0 : 500,
      'bank',
      holding: h.code,
      shares: inShares ? 50 : 0,
      category: dividendCategory,
    );
  });

  void _ofHeld(Entry Function(Holding) make) {
    final held = _l.holdings.held;
    if (held.isNotEmpty) _add(make(_of(held)));
  }

  void _edit() => _onEntry((e) {
    final spending = e.type == EntryType.expense && !e.isRefund;
    final plain =
        spending &&
        e.installments < 2 &&
        _l.account(e.account).currency == 'TWD';
    final onCard = _l.account(e.account).kind == AccountKind.card;
    final date = _day();
    final (field, value) = _of([
      ('note', 'n${_r.nextInt(50)}'),
      ('merchant', _of(shops)),
      ('date', '${BusinessDate(date.year, date.month, date.day)}'),
      (
        'tags',
        {_of(tagsPool), if (_r.nextBool()) 'x${_r.nextInt(3)}'}.toList(),
      ),
      if (e.parts.isEmpty) ('amount', e.amount + 1 + _r.nextInt(90)),
      if (plain) ('account', _of(['bank', 'cash', 'card', 'card2'])),
      if (spending) ('category', _category()),
      if (spending && onCard) ('installments', _of([0, 3, 6, 12])),
    ]);
    _l.entryCommands.replace(fromJson({...jsonOf(e), field: value}));
    _did('edit ${e.id} $field $value');
  });

  void _remove() => _onEntry((e) {
    final gone = _l.entryCommands.remove(e.id);
    _did(
      'remove ${e.id}',
      gone == null ? null : () => _l.entryCommands.restore(gone),
    );
  });

  void _removeSome() {
    final gone = _l.entryCommands.removeAll({for (final e in _some(4)) e.id});
    _did(
      'remove ${[for (final e in gone) e.id]}',
      () => _l.entryCommands.restoreAll(gone),
    );
  }

  void _bringBack() {
    if (_l.trash.all.isEmpty) return;
    final trashed = _of(_l.trash.all);
    _l.entryCommands.restoreTrashed(trashed);
    _did('bring back ${trashed.entry.id}');
  }

  void _discard() {
    if (_l.trash.all.isEmpty) return;
    final trashed = _of(_l.trash.all);
    _l.entryCommands.discardTrashed([trashed]);
    _did('discard ${trashed.entry.id}');
  }

  void _renameTag() {
    final from = _of([...tagsPool, 'x1']), to = _of([...tagsPool, 'x1', 'x2']);
    _did('tag $from to $to', _l.entryCommands.renameTag(from, to));
  }

  void _renameMerchant() {
    final named = [
      for (final s in shops)
        if (s.isNotEmpty) s,
    ];
    final from = _of(named), to = _of(named);
    _did('merchant $from to $to', _l.entryCommands.renameMerchant(from, to));
  }

  void _recategorize() {
    final to = _category(), some = _some(5);
    _l.entryCommands.recategorize(some, to);
    _did('file ${[for (final e in some) e.id]} under $to');
  }

  void _moveToAccount() {
    final to = _of(['bank', 'cash', 'card', 'card2']), some = _some(5);
    _l.entryCommands.moveToAccount(some, to);
    _did('move ${[for (final e in some) e.id]} to $to');
  }

  /// A name the app books under by itself, or none of them.
  String? _bookedName({required bool income}) => _r.nextInt(3) > 0
      ? null
      : _of([
          for (final MapEntry(:key, value: of) in bookedNames.entries)
            if (of == income) key,
        ]);

  void _renameCategory() {
    // Those the app books under by itself as often as all others.
    final stand = [
      for (final c in _l.categories.all)
        if (bookedNames.containsKey(c.name) || c.standsFor.isNotEmpty) c,
    ];
    final c = _of(_r.nextBool() ? stand : _l.categories.all);
    final name =
        _bookedName(income: c.income) ??
        '${c.name.split('~').first}~${_r.nextInt(4)}';
    _l.categoryCommands.updateCategory(c.name, c.copyWith(name: name));
    _did('rename ${c.name} to $name');
  }

  void _mergeCategory() {
    final from = _of(_l.categories.all), into = _of(_l.categories.all);
    final merge = _l.categoryCommands.mergeCategory(from.name, into.name);
    _did(
      'merge ${from.name} into ${into.name}',
      merge is Merged ? merge.undo : null,
    );
  }

  void _addCategory() {
    if (_l.categories.all.length > 16) return;
    final tops = [
      for (final c in _l.categories.forEntries(income: false))
        if (c.parent == null) c.name,
    ];
    final name = _bookedName(income: false) ?? '新${_r.nextInt(99)}';
    final parent = _r.nextBool() ? _of(tops) : null;
    _l.categoryCommands.addCategory(
      Category(name, 'food', 0xFF999999, parent: parent),
    );
    _did('add category $name under $parent');
  }

  void _archiveCategory() {
    final c = _of(_l.categories.all);
    if (_l.categories.forEntries(income: c.income).length < 2) return;
    _did(
      'archive ${c.name} ${!c.archived}',
      _l.categoryCommands.setArchived(c.name, archived: !c.archived),
    );
  }

  void _setBudget() {
    final on = _of([
      allSpending,
      allInvesting,
      _category(),
      '#${_of(tagsPool)}',
    ]);
    _l.budgetCommands.setBudget(
      on,
      _r.nextInt(9000),
      carry: _r.nextBool(),
      investing: on == allSpending && _r.nextBool(),
    );
    _did('budget $on');
  }

  void _dropBudget() {
    if (_l.budgets.all.isEmpty) return;
    final on = _of(_l.budgets.all).category;
    _did('no budget $on', _l.budgetCommands.removeBudget(on));
  }

  void _saveRecurring() {
    final all = _l.recurring.all;
    final id = all.length < 4 || _r.nextInt(6) == 0 ? _l.newId() : _of(all).id;
    final income = _r.nextInt(4) == 0;
    _l.recurringCommands.saveRecurring(
      Recurring(
        id: id,
        name: '房租',
        amount: 100 + _r.nextInt(3),
        day: 1 + _r.nextInt(31),
        account: _of(['bank', 'cash', 'card']),
        category: _category(income: income),
        income: income,
        auto: _r.nextBool(),
        unit: _of(RepeatUnit.values),
        every: _of([1, 1, 2, 10]),
        start: _l.today.subtract(Duration(days: _r.nextInt(70))),
        end: _r.nextInt(6) == 0 ? _l.today.add(const Duration(days: 20)) : null,
        merchant: _of(shops),
      ),
    );
    _did('recurring $id');
  }

  void _bookRecurring() {
    _l.recurringCommands.bookDue();
    if (_l.recurring.all.isEmpty) return;
    final item = _of(_l.recurring.all);
    final pending = _l.recurringService.pendingDate(item);
    switch (_r.nextInt(4)) {
      case 0:
        _l.recurringCommands.confirm(item);
        _did('confirm ${item.id}');
      case 1 when pending != null:
        _l.recurringCommands.skip(item, pending);
        _did('skip ${item.id} $pending');
      case 2 when item.skipped.isNotEmpty:
        _l.recurringCommands.unskip(item, item.skipped.first);
        _did('no longer skip ${item.id}');
      case _:
        _did(
          'remove ${item.id}',
          _l.recurringCommands.removeRecurring(item.id),
        );
    }
  }

  void _changeAccount() {
    final a = _of(_l.accounts.all);
    final commands = _l.accountCommands;
    switch (_r.nextInt(4)) {
      case 0:
        commands.setBalance(a.id, _r.nextInt(9000) - 1000);
        _did('balance of ${a.id}');
      case 1 when a.kind == AccountKind.card:
        commands.updateAccount(
          a.copyWith(
            closingDay: 1 + _r.nextInt(31),
            dueDay: 1 + _r.nextInt(31),
          ),
        );
        _did('bill days of ${a.id}');
      case 2 when a.kind == AccountKind.loan:
        commands.updateAccount(
          a,
          loan: (
            to: LoanTerms(
              rate: 215,
              months: 240,
              payFrom: 'bank',
              start: _l.today,
            ),
          ),
        );
        _did('terms of ${a.id}');
      case 3:
        commands.placeAccounts([
          for (final x in _l.accounts.all.reversed) x.id,
        ]);
        _did('accounts turned around');
      case _:
        commands.updateAccount(a.copyWith(name: '${a.id}${_r.nextInt(9)}'));
        _did('name of ${a.id}');
    }
  }

  void _addOrRemoveAccount() {
    final unused = [
      for (final a in _l.accounts.all)
        if (a.name == '錢包') a.id,
    ];
    if (unused.length > 2 || _r.nextBool() && unused.isNotEmpty) {
      final id = _of(unused);
      _did('remove account $id', _l.accountCommands.removeAccount(id));
    } else {
      final id = _l.newId();
      _l.accountCommands.addAccount(Account(id, '錢包', AccountKind.cash, 77));
      _did('add account $id');
    }
  }

  void _goal() {
    final commands = _l.goalCommands;
    final all = _l.goals.all;
    final goal = all.length < 3 ? null : _of(all);
    final id = goal?.id ?? _l.newId();
    if (goal == null) {
      commands.save(
        Goal(
          id: id,
          name: '旅行',
          icon: 'x',
          color: 0xFF999999,
          target: 5000,
          since: DateTime.utc(_l.today.year, _l.today.month),
          opening: 10,
        ),
      );
      return _did('goal $id');
    }
    _did('change $id', switch (_r.nextInt(4)) {
      0 => commands.setClosed(id, closed: !goal.closed),
      1 => commands.removeGoal(id),
      2 when goal.puts.isNotEmpty => commands.removePut(id, _of(goal.puts)),
      _ => commands.put(id, _r.nextInt(300) - 60),
    });
  }

  /// A file read in, which brings an account and a category and marks a
  /// record already kept.
  void _import() {
    final marked = [
      for (final e in _some(1))
        if (e.mark == null && e.type == EntryType.expense)
          e.withLinks(
            group: e.group,
            recurring: e.recurring,
            mark: EntryMark.invoice,
          ),
    ];
    final entries = [
      for (final (account, category) in [
        ('imported', _category()),
        ('cash', '匯入'),
        ('cash', _category()),
        ('cash', feeCategory),
      ])
        entryOf(
          _l.newId(),
          _day(),
          EntryType.expense,
          50 + _r.nextInt(9),
          account,
          category: category,
          tags: const ['匯入'],
        ),
    ];
    _did(
      'import ${[for (final e in entries) e.id]}',
      _l.entryCommands.addAll(
        entries,
        accounts: const [Account('imported', '匯入戶', AccountKind.cash, 0)],
        categories: [
          Category('匯入', 'food', 0xFF999999),
          if (_r.nextBool()) Category(feeCategory, 'other', 0xFF999999),
        ],
        marking: marked,
      ),
    );
  }

  void _passDays() {
    _clock.advance(Duration(days: _of([1, 1, 2, 5, 12, 31])));
    _l.checkDay();
    _l.recurringCommands.pinFirstMonths();
    if (_r.nextBool()) _l.recurringCommands.bookDue();
    _did('it is ${_l.today}');
  }

  void _capture() {
    _l.captureCommands.hear([
      Capture(
        id: 'cap${_r.nextInt(9)}',
        amount: 100 + _r.nextInt(3) * 11,
        at: _l.today,
        merchant: _of(shops),
        sources: [CaptureSource('m${_r.nextInt(30)}', 'bank')],
      ),
    ]);
    final waiting = [
      for (final c in _l.captures.all)
        if (c.state == CaptureState.waiting) c,
    ];
    if (waiting.isEmpty) return;
    final c = _of(waiting);
    _did(
      'capture ${c.id}',
      _r.nextBool()
          ? _l.captureCommands.ignore([c.id])
          : _l.captureCommands.book([
              entryOf(
                c.entryId,
                _l.today,
                EntryType.expense,
                c.amount,
                'cash',
                category: _category(),
              ),
            ]),
    );
  }

  void _draft() {
    final tab = _of(draftTabs);
    final text = _r.nextBool() ? null : '{"a":${_r.nextInt(9)}}';
    _l.attachmentCommands.setDraft(tab, text);
    _did('draft of $tab');
  }
}
