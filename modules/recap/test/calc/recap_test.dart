import 'package:core/foundation_values.dart' show YearMonth;
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_recap/src/calc/month_flow.dart';
import 'package:ledger_recap/src/calc/recap.dart';

import '../support/fake_reads.dart';

void main() {
  MonthFlow flow(
    List<Entry> entries, [
    Map<String, String> parents = const {},
  ]) => MonthFlow.of(entries, today, parentOf: (name) => parents[name]);

  group('最多花在', () {
    MostStory? most(List<Entry> entries) => MostStory.of(flow(entries));

    test('nothing spent has none', () {
      expect(most([earned(100)]), isNull);
    });

    test('how much of every 100 went there, and the next three', () {
      final story = most([
        spent(1, 500, category: '房租'),
        spent(2, 300, category: '飲食'),
        spent(3, 100, category: '交通'),
        spent(4, 60, category: '娛樂'),
        spent(5, 40, category: '醫療'),
      ])!;
      expect((story.name, story.spent, story.ofHundred), ('房租', 500, 50));
      expect(story.lunches, isNull);
      expect(story.next, [('飲食', 300), ('交通', 100), ('娛樂', 60)]);
    });

    test('what was given back under one takes nothing from the rest', () {
      final story = MostStory.of(
        MonthFlow.of(
          [
            spent(1, 300, category: '房租'),
            spent(2, 100, category: '飲食'),
            refunded(3, 200, category: '購物'),
          ],
          today,
          parentOf: (_) => null,
        ),
      )!;
      expect(story.ofHundred, 75);
    });

    test('three lunches tell what one costs, by note or by category', () {
      final rent = spent(1, 1000, category: '房租');
      final two = [spent(2, 90, note: '公司午餐'), spent(3, 110, category: '午餐')];
      expect(most([rent, ...two])!.lunches, isNull);
      expect(most([rent, ...two, spent(4, 100, note: '午餐')])!.lunches, (
        each: 100,
        count: 10,
      ));
      expect(
        most([rent, ...two, earned(9), spent(4, 100, note: '晚餐')])!.lunches,
        isNull,
      );
    });
  });

  group('最常去', () {
    VisitsStory? visits(List<Entry> entries) => VisitsStory.of(flow(entries));
    Entry at(String merchant, int day, [int amount = 100]) =>
        spent(day, amount, merchant: merchant);

    test('one visit each is no habit worth a card', () {
      expect(visits([at('甲', 1), at('乙', 2), spent(3, 9)]), isNull);
    });

    test('the one gone to most, its days in order, each and the next two', () {
      final story = visits([
        at('全聯', 9, 300),
        at('全聯', 2, 201),
        at('全聯', 5, 100),
        at('甲', 1, 10),
        at('乙', 1, 20),
        at('丙', 1, 5),
      ])!;
      expect(story.merchant, '全聯');
      expect([for (final day in story.days) day.day], [2, 5, 9]);
      expect((story.spent, story.each), (601, 200));
      expect(story.next, [('乙', 1, 20), ('甲', 1, 10)]);
    });

    test('one gone to less is not first, however much it cost', () {
      final story = visits([at('燦坤', 1, 9000), at('全聯', 2), at('全聯', 3)])!;
      expect(story.merchant, '全聯');
      expect(story.next, [('燦坤', 1, 9000)]);
    });

    test('a tie goes to the one that cost more, then by name', () {
      expect(
        visits([
          at('乙', 1), at('乙', 2), at('甲', 1), at('甲', 2), //
        ])!.merchant,
        '乙'.compareTo('甲') < 0 ? '乙' : '甲',
      );
      expect(
        visits([at('甲', 1), at('甲', 2), at('乙', 1), at('乙', 2, 101)])!.merchant,
        '乙',
      );
    });

    test(
      'mostly on weekends, on weekdays, or both; two are too few to tell',
      () {
        // 5, 6, 12 and 13 September 2026 are weekend days.
        VisitHabit? habit(List<int> days) =>
            visits([for (final day in days) at('全聯', day)])!.habit;
        expect(habit([5, 6]), isNull);
        expect(habit([5, 6, 7]), VisitHabit.weekends);
        expect(habit([7, 8, 9, 10, 5]), VisitHabit.weekdays);
        expect(habit([7, 8, 9, 5]), VisitHabit.both);
        expect(habit([7, 8, 5, 6]), VisitHabit.both);
      },
    );
  });

  group('跟上月比', () {
    VersusStory? versus(List<Entry> now, List<Entry> before) =>
        VersusStory.of(flow(now), flow(before));

    test('none with nothing spent before, or nothing changed', () {
      expect(versus([spent(1, 9)], [earned(100, month: 8)]), isNull);
      expect(versus([spent(1, 9)], [spent(2, 9, month: 8)]), isNull);
    });

    test(
      'what fell and what rose, the largest first, adds up to the month',
      () {
        final story = versus(
          [
            spent(1, 100, category: '甲'),
            spent(1, 500, category: '乙'),
            spent(1, 70, category: '丙'),
            spent(1, 90, category: '戊'),
          ],
          [
            spent(1, 300, category: '甲', month: 8),
            spent(1, 150, category: '乙', month: 8),
            spent(1, 600, category: '丁', month: 8),
            spent(1, 90, category: '戊', month: 8),
          ],
        )!;
        expect(
          [for (final c in story.less) (c.category, c.by)],
          [('丁', 600), ('甲', 200)],
        );
        expect(
          [for (final c in story.more) (c.category, c.by)],
          [('乙', 350), ('丙', 70)],
        );
        expect(story.before - story.lessBy + story.moreBy, story.now);
        expect((story.before, story.now), (1140, 760));
      },
    );

    test('the one purchase behind a rise is named; a rent paid in both, or '
        'one with no name, is not', () {
      (String, int)? once(List<Entry> now, List<Entry> before) =>
          versus(now, before)!.more.single.once;
      final small = [spent(3, 50, month: 8)];
      expect(
        once([spent(3, 50), spent(9, 700, merchant: '燦坤', note: '除濕機')], small),
        ('燦坤', 700),
      );
      expect(once([spent(3, 50), spent(9, 700, note: '除濕機')], small), (
        '除濕機',
        700,
      ));
      expect(once([spent(3, 50), spent(9, 700)], small), isNull);
      // The rise is many small ones.
      expect(
        once([
          for (var day = 1; day <= 9; day++) spent(day, 50, note: '咖啡'),
        ], small),
        isNull,
      );
      expect(
        once(
          [spent(1, 9000, note: '房租'), spent(2, 100), spent(3, 100)],
          [spent(1, 9000, note: '房租', month: 8)],
        ),
        isNull,
      );
    });

    test('a purchase under a subcategory explains its parent', () {
      const parents = {'家電': '購物'};
      final story = VersusStory.of(
        flow([spent(9, 700, category: '家電', note: '除濕機')], parents),
        flow([spent(9, 50, category: '購物', month: 8)], parents),
      )!;
      expect(story.more.single.once, ('除濕機', 700));
    });
  });

  group('the cards of a month', () {
    test('a month with nothing has none, and nothing on 首頁', () {
      final reads = FakeReads([spent(3, 10, month: 8)], goals: [goalOf()]);
      expect(recapOf(reads, september, today), isEmpty);
      expect(hasRecap(reads, september, today), isFalse);
    });

    test('one with only what is still to come has none yet', () {
      final reads = FakeReads([spent(5, 10, month: 10)]);
      final october = YearMonth(2026, 10);
      expect(recapOf(reads, october, today), isEmpty);
      expect(hasRecap(reads, october, today), isFalse);
    });

    test('one entry has 存下多少 and what it was spent on', () {
      final reads = FakeReads([spent(3, 10)]);
      expect(recapOf(reads, september, today), [
        isA<SavedStory>(),
        isA<MostStory>(),
      ]);
      expect(hasRecap(reads, september, today), isTrue);
    });

    test('all five in their order, the first goal and the others', () {
      final stories = recapOf(
        FakeReads(
          [
            earned(100),
            spent(3, 10, merchant: '全聯'),
            spent(4, 10, merchant: '全聯'),
            spent(3, 10, month: 8),
          ],
          goals: [
            goalOf(name: '甲'),
            goalOf(name: '乙'),
          ],
        ),
        september,
        today,
      );
      expect(stories, [
        isA<SavedStory>(),
        isA<MostStory>(),
        isA<VisitsStory>(),
        isA<VersusStory>(),
        isA<GoalsStory>(),
      ]);
      final GoalsStory(:main, :others) = stories.last as GoalsStory;
      expect((main.name, others.single.name), ('甲', '乙'));
      final SavedStory(:now, :before) = stories.first as SavedStory;
      expect((now.expense, before.expense), (20, 10));
    });

    test('January looks back at December', () {
      final reads = FakeReads([
        spent(3, 10, month: 1),
        for (final amount in [30])
          Entry(
            id: 'december',
            date: DateTime.utc(2025, 12, 3),
            type: EntryType.expense,
            amount: amount,
            account: 'cash',
            category: '飲食',
            note: '',
          ),
      ]);
      final story = recapOf(
        reads,
        YearMonth(2026, 1),
        today,
      ).whereType<VersusStory>().single;
      expect((story.before, story.now), (30, 10));
    });
  });
}
