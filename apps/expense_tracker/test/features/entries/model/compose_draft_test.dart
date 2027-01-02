import 'dart:convert';

import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/record_json.dart';
import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:core/fx/dated_figures.dart' show DatedFigures, MarketHistory;
import 'package:expense_tracker/src/features/entries/model/compose_draft.dart';
import 'package:expense_tracker/src/features/entries/model/compose_form.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final entry = Entry(
    id: 'e1',
    date: DateTime.utc(2026, 10, 4),
    type: EntryType.expense,
    amount: 900,
    account: 'bank',
    category: '飲食',
    note: '聚餐',
  );

  test('a draft put aside reads back as it was', () {
    final kept = ComposeDraft(
      entry,
      receipt: 'r1.etr',
      lent: const [('ann', 300), ('bo', 200)],
    );
    final back = ComposeDraft.read(kept.toJson())!;
    expect(jsonEncode(entryToJson(back.entry)), jsonEncode(entryToJson(entry)));
    expect(back.receipt, 'r1.etr');
    expect(back.lent, [('ann', 300), ('bo', 200)]);

    final plain = ComposeDraft.read(ComposeDraft(entry).toJson())!;
    expect((plain.receipt, plain.lent), (null, null));
    expect(plain.picked, isEmpty);
    // What the person picked comes back picked; a
    // name this version does not know is left out.
    final picked = ComposeDraft(
      entry,
      picked: const {DraftPick.account, DraftPick.category},
    );
    expect(ComposeDraft.read(picked.toJson())!.picked, {
      DraftPick.account,
      DraftPick.category,
    });
    final later = jsonDecode(picked.toJson()) as Map<String, Object?>;
    later['picked'] = ['account', 'later'];
    expect(ComposeDraft.read(jsonEncode(later))!.picked, {DraftPick.account});
  });

  test('a draft left on 今天 follows today when reopened', () {
    // Put aside on 10/4 with the date it opened on, 10/4.
    final left = ComposeDraft.read(
      ComposeDraft(entry, savedOn: DateTime.utc(2026, 10, 4)).toJson(),
    )!;
    expect(left.savedOn, DateTime.utc(2026, 10, 4));
    // Reopened on 10/6: the date is 10/6.
    expect(left.dateOn(DateTime.utc(2026, 10, 6)), DateTime.utc(2026, 10, 6));
    // Put aside on 10/5 with 10/4 picked: it stays 10/4.
    final picked = ComposeDraft(entry, savedOn: DateTime.utc(2026, 10, 5));
    expect(picked.dateOn(DateTime.utc(2026, 10, 6)), DateTime.utc(2026, 10, 4));
    // A draft kept before the day was noted keeps its date.
    expect(
      ComposeDraft(entry).dateOn(DateTime.utc(2026, 10, 6)),
      DateTime.utc(2026, 10, 4),
    );
  });

  test('a price without shares, a sum half typed and the form put aside '
      'under it read back', () {
    final older = ComposeDraft(entry, receipt: 'r1.etr').toJson();
    final back = ComposeDraft.read(
      ComposeDraft(
        entry,
        price: 612.5,
        sum: (field: 'amount', keys: '12−20'),
        under: older,
      ).toJson(),
    )!;
    expect(back.price, 612.5);
    expect(back.sum, (field: 'amount', keys: '12−20'));
    expect(jsonDecode(back.under!), jsonDecode(older));
    expect(ComposeDraft.read(back.under)!.receipt, 'r1.etr');
    // What the keypad cannot have typed is left out, the rest kept.
    final odd = jsonDecode(back.toJson()) as Map<String, Object?>;
    odd['sum'] = {'field': 'amount', 'keys': '12 apples'};
    odd['price'] = -3;
    odd['under'] = 'words';
    final read = ComposeDraft.read(jsonEncode(odd))!;
    expect((read.sum, read.price, read.under), (null, null, null));
    // One under it that no version could open is not kept either.
    expect(
      jsonDecode(ComposeDraft(entry, under: 'not json').toJson()),
      isNot(contains('under')),
    );
  });

  test('a draft that cannot be read is left out, never thrown', () {
    expect(ComposeDraft.read(null), isNull);
    expect(ComposeDraft.read('not json'), isNull);
    expect(ComposeDraft.read('[1, 2]'), isNull);
    expect(ComposeDraft.read('{"receipt": "r1.etr"}'), isNull);
    expect(ComposeDraft.read('{"entry": {"id": 3}}'), isNull);
  });

  test('parts of a draft of the wrong kind are left out', () {
    final json = jsonEncode({
      'entry': entryToJson(entry),
      'receipt': 42,
      'lent': [
        ['ann', 300],
        ['bo', 'two hundred'],
        'nobody',
      ],
    });
    final back = ComposeDraft.read(json)!;
    expect(back.receipt, isNull);
    expect(back.lent, [('ann', 300)]);
  });

  group('a form put aside and taken back', () {
    // A book on [today] with a US\$ board of [boards] and 飲食, 交通 and
    // the person 小明.
    Ledger book(DateTime today, Map<BusinessDate, double> boards) => Ledger(
      today: today,
      accounts: const [
        Account('bank', '銀行', AccountKind.bank, 100000),
        Account('usd', '美元', AccountKind.bank, 100000, currency: 'USD'),
        Account('amy', '小明', AccountKind.receivable, 0),
      ],
      categories: [
        Category('飲食', 'food', 0xFF5C9A83),
        Category('交通', 'home', 0xFF5B8DB0),
      ],
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      rates: {'USD': boards.values.last},
      history: MarketHistory(buying: DatedFigures({'USD': boards})),
    );

    ComposeDrafts drafts(Ledger l) =>
        ComposeDrafts(l.drafts, l.attachmentCommands, l.categories);

    ComposeForm taken(Ledger l) {
      final draft = drafts(l)[ComposeMode.expense]!;
      final form = ComposeForm(l, type: EntryType.expense)
        ..restore(draft.entry, draft.receipt);
      form.date = draft.dateOn(l.today);
      if (draft.lent != null) {
        form
          ..lent = draft.lent
          ..notePeopleGone();
      }
      return form;
    }

    test('a worth at home not typed is worked out on the day it is '
        'taken back', () {
      final oct4 = DateTime.utc(2026, 10, 4);
      final l = book(oct4, {BusinessDate(2026, 10, 4): 32.0});
      final form = ComposeForm(l, type: EntryType.expense)
        ..account = 'usd'
        ..setAmount(10000);
      // US\$100 at 32.
      expect(form.homeValue, 3200);
      final draft = ComposeDraft.of(form, oct4);
      expect(draft.entry.home, isNull);
      drafts(l)[ComposeMode.expense] = draft;
      // The next day, a board of 33.
      final next = book(DateTime.utc(2026, 10, 5), {
        BusinessDate(2026, 10, 4): 32.0,
        BusinessDate(2026, 10, 5): 33.0,
      });
      next.attachmentCommands.setDraft(
        ComposeMode.expense.name,
        l.drafts.of(ComposeMode.expense.name),
      );
      final back = taken(next);
      expect(back.date, DateTime.utc(2026, 10, 5));
      // US\$100 at 33.
      expect(back.build().home, 3300);
    });

    test('a worth at home typed is kept as typed', () {
      final oct4 = DateTime.utc(2026, 10, 4);
      final l = book(oct4, {BusinessDate(2026, 10, 4): 32.0});
      final form = ComposeForm(l, type: EntryType.expense)
        ..account = 'usd'
        ..setAmount(10000)
        ..home = 3150;
      expect(ComposeDraft.of(form, oct4).entry.home, 3150);
    });

    test('a category renamed since is found under its new name', () {
      final l = book(DateTime.utc(2026, 10, 4), {
        BusinessDate(2026, 10, 4): 32.0,
      });
      final form = ComposeForm(l, type: EntryType.expense)
        ..setAmount(100)
        ..category = '交通';
      drafts(l)[ComposeMode.expense] = ComposeDraft.of(form, l.today);
      l.categoryCommands.updateCategory(
        '交通',
        l.categories.all.firstWhere((c) => c.name == '交通').copyWith(name: '通勤'),
      );
      final back = taken(l);
      expect(back.category, '通勤');
      expect(back.problem, isNull);
    });

    test('a category merged away is said, not saved under', () {
      final l = book(DateTime.utc(2026, 10, 4), {
        BusinessDate(2026, 10, 4): 32.0,
      });
      final form = ComposeForm(l, type: EntryType.expense)
        ..setAmount(100)
        ..parts = [('飲食', 60), ('交通', 40)];
      drafts(l)[ComposeMode.expense] = ComposeDraft.of(form, l.today);
      l.categoryCommands.mergeCategory('交通', '飲食');
      final back = taken(l);
      expect(back.problem, startsWith('分類「'));
      // Picked again, it can be kept.
      back
        ..parts = null
        ..pickCategory('飲食');
      expect(back.problem, isNull);
    });

    test('a person archived since is said, not paid for', () {
      final l = book(DateTime.utc(2026, 10, 4), {
        BusinessDate(2026, 10, 4): 32.0,
      });
      final form = ComposeForm(l, type: EntryType.expense)..setAmount(400);
      drafts(l)[ComposeMode.expense] = ComposeDraft(
        form.build(),
        lent: const [('amy', 200)],
        savedOn: l.today,
      );
      l.accountCommands.updateAccount(
        l.account('amy').copyWith(archived: true),
      );
      expect(taken(l).problem, '代墊的對象已封存或刪除，請重新選擇');
    });
  });
}
