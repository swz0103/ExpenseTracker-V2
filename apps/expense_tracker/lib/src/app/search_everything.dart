import 'package:flutter/material.dart';

import '../core/ledger/ledger.dart';
import '../core/navigation/nav.dart';
import '../core/widgets/entry_tile.dart';
import '../features/entries/model/record_rows.dart';
import '../features/recurring/forms/recurring_editor.dart' show editRecurring;
import '../features/search/model/search_finder.dart' as search;
import '../features/search/ui/search_page.dart';
import 'ledger_recurring.dart';
import 'module_pages.dart';
import 'platform_services.dart';
import 'settings_search.dart';

/// 搜尋 (G1), assembled here as it finds what several features keep: the
/// records as 紀錄 lists them, the settings of this phone as 設定's own
/// search finds them, and each opened where it lives.
class SearchEverything extends StatefulWidget {
  const SearchEverything({
    super.key,
    required this.ledger,
    required this.nav,
    required this.services,
    required this.modules,
    this.start = AppRoutes.search,
  });

  final Ledger ledger;
  final Nav nav;

  /// What this phone and build offer: only settings it has are found.
  final PlatformServices services;

  /// What the modules add, their settings with it.
  final ModulePages modules;

  /// The words and the kind to open on.
  final SearchRoute start;

  @override
  State<SearchEverything> createState() => _SearchEverythingState();
}

class _SearchEverythingState extends State<SearchEverything> {
  late final _offered = offeredTopics(
    widget.services,
    widget.modules.contributions,
  );

  late final _changes = widget.ledger.watch(const {
    Topic.entries,
    Topic.accounts,
    Topic.categories,
    Topic.recurring,
  });

  late final _finder = search.SearchFinder(
    records: _records,
    settings: _settings,
    names: widget.ledger.nameService,
    recurring: widget.ledger.recurring,
    amountsHidden: () => widget.ledger.amounts.hidden,
    costs: (words, item) =>
        widget.ledger.searchService.isAmount(words, item.amount, item.account),
  );

  /// As 紀錄 lists a search: a record written as one with what was paid
  /// in it for others is one row.
  List<search.FoundRecord> _records(String words, {required bool amounts}) =>
      recordRows(
        widget.ledger.searchService.search(words, amounts: amounts),
        (_) => true,
        widget.ledger.entryQueryService,
      ).rows;

  List<search.FoundSetting> _settings(String words) => [
    for (final (:topic, :page) in findSettings(words, among: _offered))
      (
        name: topic.name,
        page: page.label,
        route: AppRoutes.settingsPart(page, sought: topic),
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final ledger = widget.ledger;
    return SearchPage(
      finder: _finder,
      changes: _changes,
      today: () => ledger.today,
      recurring: LedgerRecurring(ledger),
      record: (found, line) => EntryTile(
        ledger: ledger,
        entry: found.entry,
        merge: found.merge,
        line: line,
        onTap: () => widget.nav.showEntry(found.entry),
      ),
      start: widget.start,
      onBack: widget.nav.back,
      onOpen: widget.nav.open,
      onRecurring: (item) => editRecurring(context, ledger, item: item),
      onShowAmounts: ledger.amounts.toggle,
    );
  }
}
