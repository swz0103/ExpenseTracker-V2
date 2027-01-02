import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/search_box.dart';
import 'package:design/setting_topic.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';
import 'package:flutter/material.dart';
import 'package:kernel/kernel.dart' show Contributions;
import 'package:ledger_captures/ledger_captures.dart' show CaptureWords;
import 'package:shell/points.dart'
    show SettingsItem, SettingsPageKey, ShellPoints;

import '../core/messages/settings_messages.dart';
import '../core/navigation/back_first.dart';
import '../core/navigation/nav.dart';
import '../features/backup/ui/backup_section.dart';
import '../features/entries/ui/trash_section.dart';
import '../features/lock/ui/security_section.dart';
import '../features/reminders/ui/reminders_section.dart';
import '../features/settings/ui/broker_section.dart';
import '../features/settings/ui/preferences_section.dart';
import 'about_section.dart';
import 'module_pages.dart';
import 'platform_services.dart';

/// A setting search found, and the page it is on.
typedef FoundSetting = ({SettingTopic topic, SettingsDestination page});

/// The page of 設定 [page] is to the modules ([SettingsItem.page]).
SettingsPageKey settingsPageOf(SettingsDestination page) =>
    SettingsPageKey(page.name);

/// The settings the modules of [contributions] add to [page], in their
/// order: each module declares its words beside the cards it builds.
List<SettingTopic> _contributedTo(
  SettingsDestination page,
  Contributions contributions,
) => [
  for (final item in contributions.sorted(ShellPoints.settings))
    if (item.page == settingsPageOf(page)) ...item.topics,
];

/// Every setting [page] can show, whatever the phone: each section
/// declares its settings' words beside the cards it builds, and
/// each module's item of [contributions] its own;
/// settings_search_rules_test fails on a card built without one.
List<SettingTopic> topicsOn(
  SettingsDestination page, [
  Contributions? contributions,
]) => switch (page) {
  SettingsDestination.backup => BackupSection.topics,
  SettingsDestination.importExport => _contributedTo(
    page,
    contributions ?? _installed,
  ),
  SettingsDestination.reminders => RemindersSection.topics,
  SettingsDestination.security => SecuritySection.topics,
  SettingsDestination.appearance => AppearanceSection.topics,
  SettingsDestination.brokerFee => BrokerSection.topics,
  SettingsDestination.about => AboutSection.topics,
  SettingsDestination.trash => TrashSection.topics,
};

/// The settings [page] shows on this phone and build ([services]), so
/// search offers none the page then lacks:
/// settings_search_rules_test fails on a topic offered but not built.
List<SettingTopic> offeredOn(
  SettingsDestination page,
  PlatformServices services, [
  Contributions? contributions,
]) => switch (page) {
  SettingsDestination.backup =>
    services.backupManager == null
        ? const []
        : BackupSection.offered(drive: services.drive, phone: services.phone),
  SettingsDestination.importExport => [
    for (final topic in topicsOn(page, contributions))
      // Only where the phone has said whether it is on (AccessCard), and
      // in a build that reads mail (MailCard).
      if (switch (topic.name) {
        CaptureWords.access => services.captures.notices.offered,
        CaptureWords.mail => services.captures.mail.offered,
        CaptureWords.selfBooking => services.captures.offered,
        _ => true,
      })
        topic,
  ],
  SettingsDestination.reminders => RemindersSection.offered(
    notifier: services.notifier,
    calendar: services.calendar,
  ),
  SettingsDestination.security => SecuritySection.offered(
    keys: services.backupManager,
    privacy: services.privacy,
    preferences: services.preferences?.lock,
  ),
  SettingsDestination.appearance =>
    services.preferences == null ? const [] : AppearanceSection.topics,
  SettingsDestination.brokerFee => BrokerSection.topics,
  SettingsDestination.about => AboutSection.offered(services),
  SettingsDestination.trash => TrashSection.topics,
};

/// The modules as `installModules` installs them, for the settings of
/// every phone ([settingTopics]).
final Contributions _installed = ModulePages.installed().contributions;

/// Every setting, page by page, so one four taps away is found by typing
/// a word of it.
final List<FoundSetting> settingTopics = [
  for (final page in SettingsDestination.values)
    for (final topic in topicsOn(page)) (topic: topic, page: page),
];

/// The settings shown with [services] and the modules of
/// [contributions] (as `installModules` installs them when null), page
/// by page.
List<FoundSetting> offeredTopics(
  PlatformServices services, [
  Contributions? contributions,
]) => [
  for (final page in SettingsDestination.values)
    for (final topic in offeredOn(page, services, contributions))
      (topic: topic, page: page),
];

/// The settings of [among] (every one when null) whose name or other
/// words hold [query] (SettingTopic.matches: 臺 as 台, full-width as
/// half, any case, spaces left out); none for a blank query.
List<FoundSetting> findSettings(String query, {List<FoundSetting>? among}) => [
  for (final found in among ?? settingTopics)
    if (found.topic.matches(query)) found,
];

/// The settings' first page and the search over it: a magnifier at the top
/// right opens a field under the title, as 標籤與商家 has it, and typing
/// shows the settings found in place of the page, each opening its own on
/// it. The ✕ in the magnifier's place puts the field away and the page is
/// back.
class SettingsSearch extends StatefulWidget {
  const SettingsSearch({
    super.key,
    required this.children,
    required this.onBack,
    required this.onOpen,
    required this.services,
    this.backSteps,
    this.contributions,
    this.padding = EdgeInsets.zero,
  });

  /// What this phone and build offer: search lists only the settings
  /// shown with them.
  final PlatformServices services;

  /// What the modules add, their settings with it; null for those
  /// `installModules` installs.
  final Contributions? contributions;

  /// The first page, shown while nothing is typed.
  final List<Widget> children;

  /// The page's own sides, its header's too.
  final EdgeInsets padding;
  final VoidCallback onBack;

  /// As [Nav.backSteps]: the system back closes the field first.
  final BackSteps? backSteps;
  final ValueChanged<FoundSetting> onOpen;

  @override
  State<SettingsSearch> createState() => _SettingsSearchState();
}

class _SettingsSearchState extends State<SettingsSearch> {
  final _text = TextEditingController();

  /// Whether the field is open.
  var _searching = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _toggle() => setState(() {
    _searching = !_searching;
    _text.clear();
  });

  @override
  Widget build(BuildContext context) => BackFirst(
    steps: widget.backSteps,
    onBack: _searching ? _toggle : null,
    child: HeadedList(
      padding: widget.padding,
      header: _header(),
      children: _searching && _text.text.trim().isNotEmpty
          ? [_found()]
          : widget.children,
    ),
  );

  Widget _header() {
    final bar = CenterHeader(
      SettingsWords.title,
      onBack: widget.onBack,
      actions: [
        HeaderButton(
          key: Keys.searchSettings,
          glyph: _searching ? Glyph.close : Glyph.search,
          label: _searching ? Words.closeSearch : SettingsWords.searchHint,
          onTap: _toggle,
        ),
      ],
    );
    // One Column either way: the button stays the same one as it turns to
    // ✕, and a screen reader stays on it.
    return Column(
      children: [
        bar,
        if (_searching)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.s3),
            child: _field(),
          ),
      ],
    );
  }

  Widget _field() => TextField(
    controller: _text,
    autofocus: true,
    textInputAction: TextInputAction.search,
    onChanged: (_) => setState(() {}),
    // No ✕ of its own: the one above it clears it.
    decoration: searchBoxLook(
      context,
      hint: SettingsWords.searchHint,
      onClear: null,
    ),
  );

  /// The settings found by what is typed, or that there is none.
  Widget _found() {
    final found = findSettings(
      _text.text,
      among: offeredTopics(widget.services, widget.contributions),
    );
    if (found.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(Space.s4),
        child: Text(SettingsWords.nothingFound, style: mutedSmall),
      );
    }
    return GroupBox(
      color: AppColors.surface,
      padding: const EdgeInsets.symmetric(vertical: Space.s1),
      child: Column(
        children: [
          for (final topic in found)
            _Found(topic, onTap: () => widget.onOpen(topic)),
        ],
      ),
    );
  }
}

/// One setting found: its name, the page it is on, and an arrow.
class _Found extends StatelessWidget {
  const _Found(this.topic, {required this.onTap});

  final FoundSetting topic;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TapArea(
    label: SettingsWords.foundLabel(topic.topic.name, topic.page.label),
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.s4,
        vertical: Space.s3,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              topic.topic.name,
              style: const TextStyle(
                fontSize: TextSize.body,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Text(topic.page.label, style: mutedSmall),
          const SizedBox(width: Space.s2),
          const GlyphIcon(Glyph.next, size: 16, color: AppColors.muted),
        ],
      ),
    ),
  );
}
