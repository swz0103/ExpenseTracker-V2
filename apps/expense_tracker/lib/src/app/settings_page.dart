import 'package:flutter/material.dart';

import 'package:design/display/amount.dart';
import 'package:design/findable.dart';
import 'package:design/glyphs.dart';

import '../core/messages/backup_messages.dart';
import '../core/messages/flow_messages.dart';
import '../core/messages/settings_messages.dart';
import '../core/messages/update_messages.dart';

import 'package:shell/points.dart' show PageContext, ShellPoints;
import 'package:design/setting_topic.dart';

import 'package:design/theme.dart';
import 'package:design/design_system.dart';

import '../core/ledger/ledger.dart';
import '../core/navigation/nav.dart';
import 'platform_services.dart';
import '../features/backup/model/backup_rules.dart';
import '../features/backup/ui/backup_hero.dart';
import '../features/backup/ui/backup_section.dart';
import '../features/backup/model/backup_manager.dart' show filesOf;
import '../features/settings/ui/broker_section.dart';
import '../features/settings/ui/preferences_section.dart';
import '../features/reminders/ui/reminders_section.dart';
import '../features/entries/ui/trash_section.dart';

import 'package:design/settings_colors.dart';

import '../features/lock/ui/security_section.dart';
import 'about_section.dart';
import 'ledger_book.dart';
import 'module_pages.dart';
import 'settings_search.dart';

import 'package:design/shape.dart';
import 'package:design/spacing.dart';

import '../core/time/app_clock.dart';
import '../core/platform/preferences.dart';
import '../features/backup/model/backup_settings.dart';
import '../features/overview/forms/overview_cards.dart';
import '../features/overview/model/overview_settings.dart';
import '../features/reminders/model/reminder_settings.dart';

/// 設定: the main card saying when the ledger was last backed up and which
/// ways are on (gold after three days without one), then six cards two to
/// a row on one grey, each saying how its page stands; a magnifier at the
/// top right finds any setting by name. With [part], one of those pages.
class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.ledger,
    required this.nav,
    this.services = const PlatformServices(),
    this.part,
    this.sought,
    this.modules,
  });

  final Ledger ledger;
  final Nav nav;

  /// What the modules add to the screens; null for those
  /// [PlatformServices.modules] installed (or, with none, a fresh set).
  final ModulePages? modules;

  ModulePages get _modules =>
      modules ?? ModulePages.installed(registry: services.modules);

  /// Keys, backups, the calendar and screen hiding; none in the preview.
  final PlatformServices services;

  /// The page shown; null for the list of them.
  final SettingsDestination? part;

  /// The setting a search opened [part] on, shown and marked there.
  final SettingTopic? sought;

  @override
  Widget build(BuildContext context) {
    final preferences = services.preferences;
    return ListenableBuilder(
      // The sections count entries, accounts, categories and the trash, so
      // every topic of the records; the prices (market) change nothing here.
      listenable: Listenable.merge([
        ledger.watch(const {
          Topic.entries,
          Topic.accounts,
          Topic.categories,
          Topic.budgets,
          Topic.recurring,
        }),
        // The cards say the look chosen, the reminders on, how the backups
        // stand; 外觀與操作 says the widget's figures.
        ?preferences?.app.watch(const {PreferenceTopic.look}),
        ?preferences?.reminders.watch(const {ReminderTopic.reminders}),
        ?preferences?.backup.watch(const {
          BackupTopic.phoneBackup,
          BackupTopic.driveBackup,
        }),
        ?preferences?.overview.watch(const {OverviewTopic.homeWidget}),
        ?services.drive,
        ?services.phone,
      ]),
      builder: (context, _) {
        final part = this.part;
        return FindScope(
          sought: sought,
          // Found in the search, but this phone does not offer it (yet):
          // said, rather than a page with nothing framed.
          onMissing: () => showNote(context, FlowWords.notOnThisPhone),
          child: part == null
              ? SettingsSearch(
                  onBack: nav.back,
                  onOpen: _find,
                  services: services,
                  contributions: _modules.contributions,
                  padding: _padding,
                  children: _index(),
                )
              : HeadedList(
                  padding: _padding,
                  header: CenterHeader(part.label, onBack: nav.back),
                  children: _page(context, part),
                ),
        );
      },
    );
  }

  static const _padding = EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s6);

  void _open(SettingsDestination part) =>
      nav.open(AppRoutes.settingsPart(part));

  /// Opens the page of a setting found, on it.
  void _find(FoundSetting found) =>
      nav.open(AppRoutes.settingsPart(found.page, sought: found.topic));

  List<Widget> _index() {
    return [
      if (services.backupManager != null) ...[
        _backup(),
        const SizedBox(height: Space.s3),
      ],
      _cards(),
    ];
  }

  /// The main card: when the ledger was last backed up and which ways
  /// are on, gold once that backup is late for the rhythm chosen
  /// ([BackupRules.stale]).
  Widget _backup() {
    final folder = services.phone?.on ?? false;
    final drive = services.drive;
    final linked = drive?.linked ?? false;
    DateTime? latest;
    for (final at in [
      if (linked) drive?.backedUp,
      if (folder) services.phone?.backedUp,
    ]) {
      if (at != null && (latest == null || at.isAfter(latest))) latest = at;
    }
    final on = linked || folder;
    final every = BackupRules.rhythm(
      drive: linked,
      phone: folder,
      phoneDaily: services.preferences?.backup.phoneDaily ?? false,
    );
    final stale =
        latest != null &&
        every != null &&
        BackupRules.stale(latest, AppClock.now(), every: every);
    return BackupHero(
      at: latest,
      on: on,
      stale: stale,
      label: on ? null : BackupWords.noAutoBackup,
      onTap: () => _open(SettingsDestination.backup),
      trailing: Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          if (drive != null) _way(BackupWords.driveShort, linked),
          _way(BackupWords.folderShort, folder),
        ],
      ),
    );
  }

  /// One way of backing up, ticked when [on], said to be not set when not.
  Widget _way(String name, bool on) => Container(
    padding: const EdgeInsets.symmetric(
      horizontal: Space.s2,
      vertical: Space.s2,
    ),
    decoration: BoxDecoration(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(Radii.small),
    ),
    child: on
        ? MarkedWords(
            Glyph.check,
            name,
            style: TextStyle(
              fontSize: TextSize.small,
              fontWeight: FontWeight.w700,
              color: deepOf(SettingsColors.backup),
            ),
          )
        : Text(
            BackupWords.wayOff(name),
            style: const TextStyle(
              fontSize: TextSize.small,
              fontWeight: FontWeight.w700,
              color: AppColors.goldText,
            ),
          ),
  );

  /// The cards two to a row, each saying how its page stands; one to a
  /// row where a name would have to shrink for it: large text, or a small
  /// phone.
  Widget _cards() {
    const gap = 10.0;
    final cards = _cardList();
    return LayoutBuilder(
      builder: (context, box) {
        final half = AcrossCard.twoFit(context, box.maxWidth, [
          for (final card in cards) (card.title, card.detail),
        ], gap: gap);
        return CardGrid(
          [for (final card in cards) card.build(half: half)],
          columns: half ? 2 : 1,
          gap: gap,
        );
      },
    );
  }

  List<_IndexCard> _cardList() {
    final backupManager = services.backupManager;
    final update = services.update;
    return [
      if (services.notifier != null || services.calendar != null)
        _IndexCard(
          glyph: Glyph.bell,
          color: SettingsColors.reminders,
          title: SettingsDestination.reminders.label,
          detail: _reminders(),
          onTap: () => _open(SettingsDestination.reminders),
        ),
      if (backupManager != null || services.privacy != null)
        _IndexCard(
          glyph: Glyph.shield,
          color: SettingsColors.security,
          title: SettingsDestination.security.label,
          detail: backupManager == null
              ? SettingsWords.screenshots
              : backupManager.hasPassword
              ? SettingsWords.passwordSet
              : SettingsWords.noPassword,
          onTap: () => _open(SettingsDestination.security),
        ),
      if (services.preferences case final preferences?)
        _IndexCard(
          glyph: Glyph.moon,
          color: SettingsColors.appearance,
          title: SettingsDestination.appearance.label,
          detail: preferences.app.appearance.label,
          onTap: () => _open(SettingsDestination.appearance),
        ),
      _IndexCard(
        glyph: Glyph.swap,
        color: SettingsColors.importExport,
        title: SettingsDestination.importExport.label,
        detail: SettingsWords.importKinds,
        onTap: () => _open(SettingsDestination.importExport),
      ),
      _IndexCard(
        glyph: Glyph.reset,
        color: SettingsColors.trash,
        title: SettingsDestination.trash.label,
        detail: ledger.trash.all.isEmpty
            ? SettingsWords.trashEmpty
            : SettingsWords.trashCount(
                countOf(ledger.trash.all.length, CountUnit.entries),
              ),
        onTap: () => _open(SettingsDestination.trash),
      ),
      _IndexCard(
        glyph: Glyph.info,
        color: SettingsColors.about,
        title: SettingsDestination.about.label,
        detail: [
          if (appVersion.isNotEmpty) appVersion else AboutWords.devBuild,
          if (update?.newer != null)
            AboutWords.newer
          else if (update?.upToDate ?? false)
            AboutWords.newest,
        ].join(' · '),
        onTap: () => _open(SettingsDestination.about),
      ),
    ];
  }

  /// How many kinds of reminder are on.
  String _reminders() {
    final preferences = services.notifier?.preferences;
    final calendar = services.calendar?.chosen != null;
    final on = [
      if (preferences?.dueAlerts ?? false) 1,
      if (preferences?.budgetAlerts ?? false) 1,
      if (preferences?.dailyNudge ?? false) 1,
      if (calendar) 1,
    ].length;
    return on == 0 ? SettingsWords.noReminders : SettingsWords.remindersOn(on);
  }

  List<Widget> _page(BuildContext context, SettingsDestination part) {
    final backupManager = services.backupManager;
    final preferences = services.preferences;
    return switch (part) {
      SettingsDestination.backup => [
        if (backupManager != null)
          BackupSection(
            backupManager: backupManager,
            drive: services.drive,
            phone: services.phone,
            preferences: preferences?.backup,
          ),
      ],
      // The module's cards (ShellPoints.settings), given the app's book
      // with the backup manager's files.
      SettingsDestination.importExport => _contributed(part),
      SettingsDestination.reminders => [
        RemindersSection(
          ledger: ledger,
          notifier: services.notifier,
          calendar: services.calendar,
          onBudgets: () => nav.open(AppRoutes.budgets),
        ),
      ],
      SettingsDestination.security => [
        SecuritySection(
          keys: backupManager,
          privacy: services.privacy,
          preferences: preferences?.lock,
        ),
      ],
      SettingsDestination.appearance => [
        if (preferences != null)
          AppearanceSection(
            preferences: preferences.app,
            overviewCards: overviewCards(
              preferences.overview,
              pinWidget: services.pinWidget,
            ),
          ),
      ],
      SettingsDestination.brokerFee => [
        BrokerSection(
          book: ledger.settings,
          setBroker: ledger.settingsCommands.setBroker,
          bookChanges: ledger.watch(const {}),
        ),
      ],
      SettingsDestination.about => [
        AboutSection(ledger: ledger, services: services),
      ],
      SettingsDestination.trash => [TrashSection(ledger: ledger)],
    };
  }

  /// The cards the modules add to [part], in their order, each drawn from
  /// the app's book with the backup manager's files.
  List<Widget> _contributed(SettingsDestination part) {
    final modules = _modules;
    // The preview keeps no file: none, so 匯出 copies, and 匯入 is pasted
    // (review 105, R105-4).
    final book = LedgerBook(
      ledger,
      files: filesOf(services.backupManager),
      captures: services.captures,
    );
    final frame = AppShellNav(nav, route: modules.route);
    return [
      for (final item in modules.contributions.sorted(ShellPoints.settings))
        if (item.page == settingsPageOf(part))
          Builder(
            builder: (context) => item.build(
              context,
              PageContext(book: book, edits: book, nav: frame),
            ),
          ),
    ];
  }
}

/// A card on the settings' first page: what it is of, how that page
/// stands, and its opening.
final class _IndexCard {
  const _IndexCard({
    required this.glyph,
    required this.color,
    required this.title,
    required this.detail,
    required this.onTap,
  });

  final Glyph glyph;
  final Color color;
  final String title;
  final String detail;
  final VoidCallback onTap;

  /// The card, [half] a row wide or the whole of it.
  Widget build({required bool half}) => AcrossCard(
    key: Keys.tool(title),
    glyph: glyph,
    color: color,
    title: title,
    detail: detail,
    onTap: onTap,
    label: SettingsWords.cardLabel(title, detail),
    half: half,
  );
}
