import 'dart:async';

import 'package:flutter/material.dart';

import 'package:design/findable.dart';
import 'package:ledger_budgets/ledger_budgets.dart';

import '../../../core/ledger/ledger.dart';

import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';

import '../../../core/messages/problem_messages.dart';
import '../model/calendar_sync.dart';
import '../model/reminder_alerts.dart';
import '../model/reminder_rules.dart';
import '../model/reminders.dart';
import '../../../core/messages/reminder_messages.dart';
import '../model/reminder_settings.dart';

import 'package:design/settings_colors.dart';

import '../../../core/diagnostics/error_log.dart';

import 'package:design/display/date.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/shape.dart';
import 'package:design/setting_topic.dart';

import '../../../core/diagnostics/error_steps.dart';
import 'reminders_phone.dart';

/// 通知與提醒: four cards (到期提醒, 預算提醒, 每日記帳, Google 日曆), the
/// tick on each turning it on or off and a tap opening its details in the
/// middle of the screen; under them, one strip on what the phone allows.
class RemindersSection extends StatefulWidget {
  const RemindersSection({
    super.key,
    required this.ledger,
    this.notifier,
    this.calendar,
    this.onBudgets,
  });

  final Ledger ledger;
  final Notifier? notifier;
  final CalendarSync? calendar;

  /// Opens 預算管理, where each budget's warning is set.
  final VoidCallback? onBudgets;

  // What search finds here (N8): each topic marks its card.
  static const topics = [
    ReminderTopics.due,
    ReminderTopics.budget,
    ReminderTopics.daily,
    ReminderTopics.linkCalendar,
    ReminderTopics.phone,
  ];

  /// The [topics] whose cards the section shows with these services: the
  /// notifications' only where the phone posts them, the calendar's only
  /// with a calendar, the phone's strip once a notification is on (it
  /// shows when the phone has answered, a moment after the page opens)
  /// (review 39 #4).
  static List<SettingTopic> offered({
    Notifier? notifier,
    CalendarSync? calendar,
  }) {
    final preferences = notifier?.preferences;
    return [
      if (preferences != null) ...[
        ReminderTopics.due,
        ReminderTopics.budget,
        ReminderTopics.daily,
      ],
      if (calendar != null) ReminderTopics.linkCalendar,
      if (preferences != null &&
          (preferences.dueAlerts ||
              preferences.dailyNudge ||
              preferences.budgetAlerts))
        ReminderTopics.phone,
    ];
  }

  @override
  State<RemindersSection> createState() => _RemindersSectionState();
}

class _RemindersSectionState extends State<RemindersSection>
    with WidgetsBindingObserver, CalendarActions {
  /// What the phone allows, read again when back from its settings.
  ReminderStatus? _status;

  Ledger get _ledger => widget.ledger;

  @override
  ReminderBook get reminderBook => reminderBookOf(_ledger);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _readStatus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _readStatus();
  }

  Future<void> _readStatus() async {
    final notifier = widget.notifier;
    if (notifier == null) return;
    try {
      final status = await notifier.port.status();
      if (mounted) setState(() => _status = status);
    } on Object catch (error, stack) {
      // A phone that cannot say shows no status.
      ErrorLog.instance.record(ErrorSteps.notificationStatus, error, stack);
    }
  }

  /// Turns a kind of notification on, once the phone allows them.
  Future<void> _notify(
    Notifier notifier, {
    bool? due,
    bool? nudge,
    bool? budget,
  }) async {
    final turningOn = (due ?? false) || (nudge ?? false) || (budget ?? false);
    if (turningOn) {
      bool allowed;
      try {
        allowed = await notifier.port.access();
      } on Object catch (error, stack) {
        ErrorLog.instance.record(
          ErrorSteps.notificationPermission,
          error,
          stack,
        );
        allowed = false;
      }
      if (!allowed) {
        if (mounted) showNote(context, ReminderMessages.accessRefused);
        return;
      }
    }
    notifier.preferences.update(
      dueAlerts: due,
      dailyNudge: nudge,
      budgetAlerts: budget,
    );
    unawaited(_readStatus());
  }

  /// Asks again to post notifications; turned off in the system
  /// settings, only the person can turn them back on there.
  Future<void> _askAccess(Notifier notifier) async {
    bool allowed;
    try {
      allowed = await notifier.port.access();
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.notificationPermission, error, stack);
      allowed = false;
    }
    if (!allowed && mounted) showNote(context, ReminderMessages.accessOff);
    await _readStatus();
  }

  Future<void> _pickNudgeTime(Notifier notifier) async {
    final preferences = notifier.preferences;
    final picked = await pickTime(
      context,
      initial: TimeOfDay(
        hour: preferences.nudgeHour,
        minute: preferences.nudgeMinute,
      ),
      title: ReminderMessages.nudgeTimeTitle,
      color: SettingsColors.daily,
    );
    if (picked != null) {
      preferences.update(nudgeHour: picked.hour, nudgeMinute: picked.minute);
    }
  }

  /// Reminders on the minute need the phone's permission for alarms,
  /// given in its settings.
  Future<void> _exact(Notifier notifier, bool on) async {
    notifier.preferences.update(exactReminders: on);
    if (on && _status?.exact == false) {
      showNote(context, ReminderMessages.allowAlarms);
      await notifier.port.openExactSettings();
    }
  }

  Future<void> _test(Notifier notifier) async {
    try {
      await notifier.port.test(exact: notifier.preferences.exactReminders);
      if (mounted) showNote(context, ReminderMessages.testSent);
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.testNotification, error, stack);
      if (mounted) {
        showNote(context, problemNote(ReminderMessages.testFailed, error));
      }
    }
  }

  /// Whether a kind of notification the person turned on can come: shown
  /// on only while the phone allows notifications as well, so a card
  /// never says on while nothing would be posted.
  bool _shownOn(bool asked) => asked && _status?.notifications != false;

  /// 去開 for the battery: the app's own page of the system settings, and
  /// what to choose there.
  Future<void> _battery(Notifier notifier) async {
    try {
      await notifier.port.openBatterySettings();
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.notificationStatus, error, stack);
    }
    if (mounted) showNote(context, ReminderMessages.batteryHow);
  }

  /// What the daily nudge's time can be trusted to: on the minute when
  /// asked for and allowed, else as late as the phone may post it.
  String _nudgeTiming(ReminderSettings preferences) =>
      preferences.exactReminders && _status?.exact != false
      ? ReminderMessages.onTime
      : ReminderMessages.lateTiming(ReminderTiming.inexactLateness);

  // The details of each card.

  void _dueDetails(Notifier notifier) {
    final preferences = notifier.preferences;
    showCenterPanel(
      context,
      glyph: Glyph.bell,
      color: SettingsColors.reminders,
      title: ReminderMessages.due,
      detail: ReminderMessages.dueAbout,
      value: () => _shownOn(preferences.dueAlerts),
      onChanged: (on) => _notify(notifier, due: on),
      body: (context) {
        // With amounts hidden, none here either, as on the phone's shade
        // (R116-2).
        final hidden = _ledger.amounts.hidden;
        final coming = [
          for (final r in reminderBookOf(_ledger).reminders().take(4))
            hidden ? r.withoutAmount : r,
        ];
        final chips = [for (final r in coming) (r.day, r.halves)];
        return ReminderLabelled(
          ReminderMessages.dueComing,
          coming.isEmpty
              ? Text(
                  ReminderMessages.nothingDueWithin(ReminderTiming.horizonDays),
                  style: mutedSmall,
                )
              : CardGrid(
                  [
                    for (final (day, (what, about)) in chips)
                      ReminderChip(
                        color: SettingsColors.reminders,
                        top: '${formatMd(day)} $what',
                        bottom: about,
                      ),
                  ],
                  gap: 10,
                  fit: ReminderChip.fitOf([
                    for (final (_, (_, about)) in chips) about,
                  ]),
                ),
        );
      },
    );
  }

  void _budgetDetails(Notifier notifier) {
    final preferences = notifier.preferences;
    final onBudgets = widget.onBudgets;
    showCenterPanel(
      context,
      glyph: Glyph.pie,
      color: SettingsColors.budget,
      title: ReminderMessages.budget,
      detail: ReminderMessages.budgetAbout,
      value: () => _shownOn(preferences.budgetAlerts),
      onChanged: (on) => _notify(notifier, budget: on),
      body: (context) {
        // Those that allow something this month, as the alerts read them
        // (review 158, R158-7).
        final today = _ledger.today;
        final budgets = [
          for (final line in _ledger.budgetSpending.budgetService.lines(
            today.year,
            today.month,
          ))
            line.budget,
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ReminderLabelled(
              ReminderMessages.budgetNow,
              budgets.isEmpty
                  ? const EmptyState.inline(ReminderMessages.noBudgets)
                  : CardGrid([
                      for (final b in budgets.take(4))
                        ReminderChip(
                          color: SettingsColors.budget,
                          top: ReminderMessages.budgetUsed,
                          bottom: ReminderMessages.budgetChip(
                            b.category == allSpending
                                ? BudgetWords.total
                                : b.category,
                            b.warning,
                          ),
                        ),
                    ], gap: 10),
            ),
            if (onBudgets != null)
              Padding(
                padding: const EdgeInsets.only(top: Space.s2),
                child: TextButton.icon(
                  style: wordButton(
                    deepOf(SettingsColors.budget),
                    minimumSize: Size(0, Controls.button),
                    alignment: Alignment.centerLeft,
                  ),
                  onPressed: () {
                    Navigator.of(context).pop();
                    onBudgets();
                  },
                  icon: const GlyphIcon(Glyph.pie, size: 18),
                  label: const Text(
                    ReminderMessages.toBudgets,
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  void _dailyDetails(Notifier notifier) {
    final preferences = notifier.preferences;
    const color = SettingsColors.daily;
    showCenterPanel(
      context,
      glyph: Glyph.calendar,
      color: color,
      title: ReminderMessages.daily,
      detail: ReminderMessages.dailyAbout,
      value: () => _shownOn(preferences.dailyNudge),
      onChanged: (on) => _notify(notifier, nudge: on),
      body: (context) => ListenableBuilder(
        listenable: preferences.watch(const {ReminderTopic.reminders}),
        builder: (context, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ColorCard(
              color: color,
              amount: 0.16,
              radius: Radii.large,
              // The time too, not only what it is for.
              label: ReminderMessages.nudgeAt(
                formatHm(preferences.nudgeHour, preferences.nudgeMinute),
              ),
              onTap: () => _pickNudgeTime(notifier),
              padding: const EdgeInsets.symmetric(vertical: Space.s4),
              child: Center(
                child: Text(
                  formatHmSpaced(
                    preferences.nudgeHour,
                    preferences.nudgeMinute,
                  ),
                  style: TextStyle(
                    fontSize: TextSize.hero,
                    fontWeight: FontWeight.w800,
                    color: deepOf(color),
                  ),
                ),
              ),
            ),
            const SizedBox(height: Space.s2),
            ReminderToggleRow(
              color: color,
              title: ReminderMessages.exact,
              detail: preferences.exactReminders
                  ? ReminderMessages.exactNeedsAlarm
                  : ReminderMessages.lateWithout(
                      ReminderTiming.inexactLateness,
                    ),
              value: preferences.exactReminders,
              onChanged: (on) => _exact(notifier, on),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final notifier = widget.notifier;
    final calendar = widget.calendar;
    final preferences = notifier?.preferences;
    final status = _status;
    final asked =
        preferences != null &&
        (preferences.dueAlerts ||
            preferences.dailyNudge ||
            preferences.budgetAlerts);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CardGrid(
          [
            if (notifier != null && preferences != null) ...[
              SettingCard(
                topic: ReminderTopics.due,
                glyph: Glyph.bell,
                color: SettingsColors.reminders,
                title: ReminderMessages.due,
                detail: ReminderMessages.dueCard(
                  formatHm(ReminderTiming.morningHour, 0),
                ),
                value: _shownOn(preferences.dueAlerts),
                onChanged: (on) => _notify(notifier, due: on),
                onTap: () => _dueDetails(notifier),
              ),
              SettingCard(
                topic: ReminderTopics.budget,
                glyph: Glyph.pie,
                color: SettingsColors.budget,
                title: ReminderMessages.budget,
                detail: ReminderMessages.budgetCard,
                value: _shownOn(preferences.budgetAlerts),
                onChanged: (on) => _notify(notifier, budget: on),
                onTap: () => _budgetDetails(notifier),
              ),
              SettingCard(
                topic: ReminderTopics.daily,
                glyph: Glyph.calendar,
                color: SettingsColors.daily,
                title: ReminderMessages.daily,
                detail: ReminderMessages.dailyCard(
                  formatHm(preferences.nudgeHour, preferences.nudgeMinute),
                  _nudgeTiming(preferences),
                ),
                value: _shownOn(preferences.dailyNudge),
                onChanged: (on) => _notify(notifier, nudge: on),
                onTap: () => _dailyDetails(notifier),
              ),
            ],
            if (calendar != null)
              SettingCard(
                topic: ReminderTopics.linkCalendar,
                glyph: Glyph.calendar,
                color: SettingsColors.calendar,
                title: ReminderMessages.calendarTitle,
                detail: calendar.chosen == null
                    ? ReminderMessages.calendarAbout
                    : ReminderMessages.calendarLinked(
                        amounts: calendar.amounts,
                      ),
                value: calendar.chosen != null,
                onChanged: (on) =>
                    on ? linkCalendar(calendar) : forgetCalendar(calendar),
                onTap: () => calendar.chosen == null
                    ? linkCalendar(calendar)
                    : calendarDetails(calendar),
              ),
          ],
          columns: 1,
          gap: 10,
        ),
        if (notifier != null && asked) ...[
          const SizedBox(height: Space.s2),
          Text(
            ReminderMessages.quiet(
              formatHm(ReminderTiming.quietFrom, 0),
              formatHm(ReminderTiming.quietUntil, 0),
            ),
            style: mutedSmall,
          ),
        ],
        if (notifier != null && asked && status != null) ...[
          const SizedBox(height: Space.s3),
          Findable(
            topic: ReminderTopics.phone,
            child: ReminderPhoneStrip(
              status: status,
              exact: notifier.preferences.exactReminders,
              onTest: () => _test(notifier),
              onNotifications: () => _askAccess(notifier),
              onExact: notifier.port.openExactSettings,
              onBattery: () => _battery(notifier),
            ),
          ),
        ],
      ],
    );
  }
}

/// What falls due in [book], as the calendar and the notifications
/// follow it: one per ledger, so they share what it works out per change
/// (review 113, R113-4).
ReminderBook reminderBookOf(Ledger book) =>
    _reminderBooks[book] ??= _reminderBookOf(book);

/// The book of each ledger, kept for as long as the ledger is.
final _reminderBooks = Expando<ReminderBook>('reminderBooks');

ReminderBook _reminderBookOf(Ledger ledger) => ReminderBook(
  // Heard with how amounts are shown too: the notifications follow 隱藏金額.
  changes: ledger.watch(reminderTopics),
  clock: () => ledger.today,
  revision: () => ledger.revision,
  recurring: ledger.recurring,
  recurringService: ledger.recurringService,
  accounts: ledger.accounts,
  statementService: ledger.statementService,
  entries: ledger.entries,
  budgetService: ledger.budgetSpending.budgetService,
  categories: ledger.categories,
  usual: () => [
    // Not on an account put away since.
    for (final entry in ledger.entryQueryService.usual())
      if (!ledger.accounts.resolve(entry.account).archived) entry,
  ].take(ReminderTiming.mostUsual).toList(),
  amountsHidden: () => ledger.amounts.hidden,
);
