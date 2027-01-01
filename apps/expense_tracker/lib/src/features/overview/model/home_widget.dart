import 'package:ledger_budgets/ledger_budgets.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart' show Listenable, VoidCallback;

import 'package:design/display/amount.dart';

import '../../../../design_system/display/status.dart';

import 'package:core/foundation_values.dart'
    show BusinessDate, YearMonth, startOfWeek, weekdayIndex;

import '../../../core/ledger/ledger.dart';
import 'overview_settings.dart';
import 'widget_today.dart';
import 'widget_usual.dart';
import '../../../core/platform/preference_choices.dart';
import '../../../core/platform/replaced_files.dart';
import '../../../core/diagnostics/error_log.dart';
import '../../../core/diagnostics/error_steps.dart';
import '../../../core/messages/amount_messages.dart' show usedShare;
import '../../../core/messages/widget_messages.dart';

import 'package:core/time/utc_days.dart';

/// The topics of the ledger the home-screen widget's figures rest on: the
/// month's spending (entries, with the accounts and categories that say
/// what counts) and the budgets. Not the market, the drafts or the
/// receipts: none of them moves a figure. How amounts
/// are shown (隱藏金額) is heard by every watcher.
const widgetTopics = {
  Topic.entries,
  Topic.accounts,
  Topic.categories,
  Topic.budgets,
};

/// The parts of the ledger the home-screen widget is written from, its
/// clock, and its changes to follow
/// (docs/architecture.md).
final class WidgetBook implements Listenable {
  WidgetBook({
    required this._changes,
    required this._clock,
    required this.reportService,
    required this.budgetService,
    required this.usual,
    required this.currencyOf,
    this._amountsHidden,
  });

  final Listenable _changes;
  final DateTime Function() _clock;

  /// The app's 隱藏金額 switch, read each time; never hidden when none.
  final bool Function()? _amountsHidden;

  /// Whether amounts are hidden in the app now: the widget then keeps
  /// none either.
  bool get amountsHidden => _amountsHidden?.call() ?? false;
  final ReportService reportService;
  final BudgetService budgetService;

  /// What is recorded again and again lately, the most often first
  /// (`EntryQueryService.usual`), and the currency an entry's account
  /// keeps: 一鍵記's.
  final List<Entry> Function() usual;
  final String Function(Entry entry) currencyOf;

  /// The ledger's today, read each time.
  DateTime get today => _clock();

  @override
  void addListener(VoidCallback listener) => _changes.addListener(listener);

  @override
  void removeListener(VoidCallback listener) =>
      _changes.removeListener(listener);
}

/// What the home-screen widget 本月概況 shows for [figures], as the text it
/// shows and nothing more; null when it shows no figures. With
/// [WidgetFigures.percent] no amount is kept at all: the share of the
/// month's total budget used, and this week's days only as heights.
///
/// This is the one place that decides what leaves the encrypted book for
/// the home screen, which anyone holding the phone sees, locked or not:
/// nothing until the person chose a level ([WidgetFigures]), amounts only
/// under [WidgetFigures.amounts], and none of them while amounts are
/// hidden in the app ([WidgetBook.amountsHidden]). Whatever is not
/// allowed is never written, so it is not on disk in plain form; the
/// widget draws what is written and decides nothing.
///
/// `budget` and `detail` sit under the budget bar, left and right;
/// `pace` is how far through the month today is, a mark on that bar;
/// `week` is each day from Sunday as a share of the week's largest day,
/// -1 for days still to come; `shortLabel` and `shortFigure` are what the
/// widget shows when made small; `date` is the day it was written.
///
/// The widget decides nothing: `ahead` holds, for each later day
/// of the month, what it shows that day with nothing more recorded: the
/// month's figures and the budget's state, the week, today's place in it,
/// the pace and the week's total, as the book shows them that day, a
/// 預定 entry counted once its day comes. So
/// the widget moves on by itself while the app is not opened; `stale`
/// holds the words it shows once the month is over.
///
/// `usual` is 一鍵記's ([usualFace]), only with [listsUsual]: while a
/// widget that lists them is on the home screen. It is there whatever
/// [figures] are chosen, as placing it chose it, and names amounts only
/// where the figures do; with no figures it is all there is.
Map<String, Object?>? widgetSnapshot(
  WidgetBook book,
  WidgetFigures figures, {
  bool listsUsual = false,
}) {
  final amounts = figures == WidgetFigures.amounts && !book.amountsHidden;
  final month = amounts || figures == WidgetFigures.percent
      ? _monthFace(book, amounts: amounts)
      : null;
  if (!listsUsual) return month;
  return {
    'v': _version,
    ...?month,
    'usual': usualFace(
      book.usual(),
      currencyOf: book.currencyOf,
      amounts: amounts,
    ),
  };
}

/// The snapshot's shape.
const _version = 2;

/// The month's part of [widgetSnapshot]: its figures, and today's, with
/// [amounts] or only as shares.
Map<String, Object?> _monthFace(WidgetBook book, {required bool amounts}) {
  final today = book.today;
  final m = today.month;
  final written = BusinessDate.of(today);
  // What the whole budget's status is decided on (wholeStatus), held
  // against the month's spending as it stands on the day shown; null when
  // it allows nothing: the one reading of whether there is one.
  final limits = book.budgetService.wholeBudget(today.year, today.month);
  final hasBudget = limits != null;
  final allowance = limits?.allowed ?? 0;
  final days = monthEnd(today.year, m).day;

  // What each day spent once come, read once, from
  // the Sunday of the week written to the month's end: every day a face
  // shows. A day's entries count from that day on (countsOn), so as of a
  // later day it spent the same, and as of an earlier one nothing.
  final from = startOfWeek(written).asUtcMidnight;
  final last = written.asUtcMidnight.add(Duration(days: days - written.day));
  final daily = <int>[];
  for (var at = from; !at.isAfter(last); at = at.add(const Duration(days: 1))) {
    daily.add(
      book.reportService.spentOn(at, asOf: at) +
          // As the budget counts it, which the month's figure does too.
          (hasBudget ? book.budgetService.besideSpendingOn(at) : 0),
    );
  }
  int spentBy(DateTime on, DateTime asOf) =>
      countsOn(on, asOf) ? daily[on.difference(from).inDays] : 0;

  // What the widget shows on [day], the month having spent [spent] by
  // then: the one place each figure is worked out, for the day written
  // and every day ahead alike.
  Map<String, Object?> face(BusinessDate day, int spent) {
    // Decided by the budget rules, worded by the status presentation: the
    // widget shows these words and colours by `state`.
    final status = limits == null
        ? null
        : budgetStatus(
            spent: spent,
            limit: limits.allowed,
            warningPercent: limits.warning,
          );
    final over = status is BudgetOver;
    final state = status == null ? '' : budgetLook(status).id;
    final used = hasBudget ? percent(spent, allowance) : null;
    final pace = hasBudget ? percent(day.day, days) : null;
    // The same days as 總覽's week, from Sunday, each as it counts on
    // [day]: a 預定 entry once its day has come.
    final first = startOfWeek(day).asUtcMidnight;
    final daySpent = [
      for (var i = 0; i < 7; i++)
        spentBy(first.add(Duration(days: i)), day.asUtcMidnight),
    ];
    final weekday = weekdayIndex(day);
    final week = _weekHeights(daySpent, weekday);
    final onDay = daySpent[weekday];
    final today = todayFace(
      amounts: amounts,
      month: m,
      allowance: limits?.allowed,
      before: spent - onDay,
      spent: onDay,
      daysLeft: days - day.day + 1,
      state: state,
    );
    if (!amounts) {
      // No amount at all: the share used, and the week only as heights.
      return {
        'figure': used == null ? '—' : usedShare(used),
        'detail': used == null
            ? WidgetWords.noBudget
            : over
            ? StatusWords.over
            : '',
        'state': state,
        'progress': used?.clamp(0, 100),
        'pace': pace,
        'week': week,
        'weekTotal': '',
        'today': weekday,
        'shortLabel': WidgetWords.monthBudget(m),
        'shortFigure': used == null ? '—' : usedShare(used),
        ...today,
      };
    }
    return {
      'figure': groupDigits(spent),
      'detail': status == null
          ? WidgetWords.noBudget
          : '${budgetLead(status)} ${groupDigits(budgetFigure(status))}',
      'state': state,
      'progress': used?.clamp(0, 100),
      'pace': pace,
      'week': week,
      'weekTotal': groupDigits(daySpent.fold(0, (a, b) => a + b)),
      'today': weekday,
      'shortLabel': status == null
          ? WidgetWords.monthSpent(m)
          : over
          ? WidgetWords.monthOver(m)
          : WidgetWords.monthLeft(m),
      'shortFigure': status == null
          ? groupDigits(spent)
          : groupDigits(budgetFigure(status)),
      ...today,
    };
  }

  // Each later day of the month, by its date: the month has spent by then
  // what it has today, and each day since as it counts once come.
  final all = book.reportService.expense(today.year, m);
  final figured = limits?.spent ?? all;
  var spent = figured;
  final shown = face(written, spent);
  final ahead = <String, Object?>{};
  final start = written.asUtcMidnight;
  for (var n = 1; written.day + n <= days; n++) {
    final at = start.add(Duration(days: n));
    spent += spentBy(at, at);
    ahead[BusinessDate.of(at).toString()] = face(BusinessDate.of(at), spent);
  }
  return {
    'v': _version,
    'month': YearMonth(today.year, m).toString(),
    'date': written.toString(),
    // Not 支出 when the budget leaves some of it out: 總覽's says more.
    'title': amounts && figured == all
        ? WidgetWords.monthSpent(m)
        : WidgetWords.monthBudget(m),
    'budget': amounts && hasBudget
        ? WidgetWords.budgetOf(groupDigits(allowance))
        : '',
    ...shown,
    'ahead': ahead,
    'stale': widgetStaleFace,
  };
}

/// Each day of [daySpent] as a share of the week's largest day, -1 for
/// the days after [weekday].
List<int> _weekHeights(List<int> daySpent, int weekday) {
  final most = daySpent.fold(0, (a, b) => max(a, b));
  return [
    for (var i = 0; i < 7; i++)
      i > weekday
          ? -1
          : most <= 0
          ? 0
          : percent(max(daySpent[i], 0), most),
  ];
}

/// Keeps the widget's snapshot (`widget.json` beside the book) up to
/// date while the book is open, and asks the widget to show it again;
/// the widget reads only that file, so it shows the figures the person
/// chose to show while the book is locked too. With no figures to show
/// ([widgetSnapshot] gives none) the file is removed, and the widget says
/// amounts are hidden.
final class HomeWidget {
  HomeWidget(
    this._file,
    this._preferences, {
    required this._refresh,
    this._listsUsual = _never,
    this._wait = const Duration(seconds: 1),
  });

  static Future<bool> _never() async => false;

  final File _file;
  final OverviewSettings _preferences;

  /// What the widget shows, the one setting it reads: a backup noted, or
  /// a theme chosen, writes nothing.
  late final _figures = _preferences.watch(const {OverviewTopic.homeWidget});

  /// Tells the widget to read the file again.
  final Future<void> Function() _refresh;

  /// Whether a widget that lists what is recorded again and again
  /// ([HomeWidgetKind.listsUsual]) is on the home screen now, asked before
  /// each writing: no shop's name is written for a phone without one.
  final Future<bool> Function() _listsUsual;

  /// Changes made one after another are written once.
  final Duration _wait;

  WidgetBook? _book;
  Timer? _timer;

  /// What was written last; [_written] is false until the first time, so
  /// a file left by an earlier run is replaced or removed.
  String? _last;
  var _written = false;

  void follow(WidgetBook book) {
    _book = book;
    book.addListener(_soon);
    _figures.addListener(_soon);
    unawaited(update(again: true));
  }

  void stop() {
    _timer?.cancel();
    _book?.removeListener(_soon);
    _figures.removeListener(_soon);
    _book = null;
  }

  void _soon() {
    _timer?.cancel();
    _timer = Timer(_wait, () => unawaited(update()));
  }

  /// Writes the snapshot when it changed, and tells the widget; one after
  /// another, so the file is never written twice at once. With [again] the
  /// widget is told even when nothing changed: the app came back, so what
  /// was recorded with a tap is in the book and is no longer to be undone
  /// there, and a widget may have been placed meanwhile.
  Future<void> update({bool again = false}) =>
      _pending = _pending.then((_) => _update(again: again));
  Future<void> _pending = Future.value();

  Future<void> _update({required bool again}) async {
    try {
      final listsUsual = await _listsUsual();
      // Read after the phone answered: the book may be closed since.
      final book = _book;
      if (book == null) return;
      final snapshot = widgetSnapshot(
        book,
        _preferences.widgetFigures,
        listsUsual: listsUsual,
      );
      final text = snapshot == null ? null : jsonEncode(snapshot);
      if (_written && text == _last) {
        if (again) await _refresh();
        return;
      }
      _written = true;
      _last = text;
      if (text == null) {
        if (_file.existsSync()) await _file.delete();
      } else {
        // Written beside, then renamed over: the widget never reads half.
        await _file.parent.create(recursive: true);
        await replaceFile(_file, utf8.encode(text));
      }
      await _refresh();
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.homeWidget, error, stack);
    }
  }
}
