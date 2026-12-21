import 'dart:async';

import 'package:flutter/material.dart';
import 'package:design/display/amount.dart';
import 'package:design/glyphs.dart';
import 'package:design/haptics.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';
import 'package:design/spacing.dart';
import 'package:design/motion.dart';
import 'package:design/words/words.dart';
import 'package:ledger_budgets/ledger_budgets.dart';

import '../features/entries/forms/composer.dart';
import 'composer_editors.dart';
import '../core/ledger/ledger.dart';
import '../core/widgets/entry_tile.dart' show deleteEntries;
import '../core/widgets/problem_note.dart';
import '../core/platform/quick_action.dart';
import '../core/widgets/tour.dart';
import 'phone_broker.dart';
import 'platform_services.dart';
import '../features/accounts/ui/account_page.dart';
import '../features/accounts/ui/accounts.dart';
import '../features/categories/ui/categories_page.dart';
import 'review_page.dart';
import '../features/tags/ui/tag_page.dart';
import '../features/tags/ui/tags_page.dart';
import '../features/entries/ui/entries_page.dart';
import 'more_page.dart';
import '../core/navigation/nav.dart';
import '../features/overview/ui/overview.dart';
import 'settings_page.dart';
import '../core/widgets/shown_amounts.dart';
import 'start_steps.dart';
import 'between_frames.dart';
import '../core/messages/tour_messages.dart';
import 'ledger_book.dart';
import 'module_pages.dart';
import '../core/messages/shell_messages.dart';

enum _Tab { overview, ledger, accounts, more }

/// The app frame: the page, and 總覽、紀錄、記一筆、帳戶、更多 along the
/// bottom. Pages under 更多 and each account open in
/// place with a back arrow; the system back closes them first.
class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.ledger,
    this.services = const PlatformServices(),
    this.tour = false,
  });

  final Ledger ledger;

  /// Walks through 記一筆, the month's figures and 更多 first: for a
  /// ledger just started.
  final bool tour;

  /// Keys, backups, the calendar and screen hiding; none in the preview.
  final PlatformServices services;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  var _tab = _Tab.overview;

  /// The page over the tabs. A ledger reopened after a restore was given
  /// up starts on the page the person left from.
  late AppRoute? _page = widget.services.takeReturn?.call();
  late var _touring = widget.tour;

  /// The places the tour lights.
  final _recordKey = GlobalKey();
  final _summaryKey = GlobalKey();
  final _moreKey = GlobalKey();

  void _toured() {
    setState(() => _touring = false);
    widget.services.preferences?.app.update(started: true);
  }

  Widget _tour() => Tour(
    onDone: _toured,
    stops: [
      TourStop(
        target: _recordKey,
        round: true,
        pad: 10,
        glyph: Glyph.add,
        title: TourWords.recordTitle,
        detail: TourWords.recordDetail,
      ),
      TourStop(
        target: _summaryKey,
        pad: 6,
        glyph: Glyph.eye,
        title: TourWords.summaryTitle,
        detail: TourWords.summaryDetail,
      ),
      TourStop(
        target: _moreKey,
        round: true,
        pad: 8,
        glyph: Glyph.safe,
        title: TourWords.backupTitle,
        detail: TourWords.backupDetail,
      ),
    ],
  );

  /// What the modules add to the screens.
  late final _modules = ModulePages.installed(widget.services.modules);

  late final Nav _nav = Nav(
    open: _open,
    back: () => setState(() => _page = _parent),
    compose: _compose,
    showEntry: (entry) => _compose(entry: entry),
    changeEntry: (entry, start) => _compose(entry: entry, start: start),
    market: widget.services.market,
    saveFile: widget.services.backupManager?.exportBytes,
  );

  @override
  void initState() {
    super.initState();
    widget.ledger.problem.addListener(_report);
    _bringBrokerIntoBook();
    _brokerWatch.addListener(_bringBrokerIntoBook);
    widget.services.quick?.addListener(_quickAction);
    // An action the app was opened with waits for the first frame; so
    // does answering every stock's holdings, a step between frames, which
    // the first sale save would otherwise pay for (PERF-3), then the
    // search text, which the first letter typed would (PRF-03), then the
    // records 更多 counts, which opening it would (R148-2).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _quickAction();
      unawaited(_prepare());
    });
  }

  final _betweenFrames = BetweenFrames();

  Future<void> _prepare() async {
    final ledger = widget.ledger;
    await ledger.entryValidator.prepare(_betweenFrames.next);
    await ledger.searchService.prepareSearch(_betweenFrames.next);
    await ledger.prepareReview(_betweenFrames.next);
  }

  /// Keeps the book's broker terms and the phone's copy in step (D146).
  late final _phoneBroker = PhoneBroker(
    widget.ledger,
    widget.services.preferences?.app,
  );
  void _bringBrokerIntoBook() => _phoneBroker.keepInStep();

  /// Follows the book's settings only: they change, or the book is read
  /// again; an entry saved does not tell it (FIX-R53e).
  late final _brokerWatch = widget.ledger.settings.changes;

  @override
  void dispose() {
    _betweenFrames.stop();
    widget.services.quick?.removeListener(_quickAction);
    _brokerWatch.removeListener(_bringBrokerIntoBook);
    widget.ledger.problem.removeListener(_report);
    super.dispose();
  }

  /// Opens the composer a shortcut, the widget or a notification asked
  /// for, once.
  void _quickAction() {
    final quick = widget.services.quick;
    final asked = quick?.value;
    if (quick == null || asked == null || !mounted) return;
    quick.value = null;
    Navigator.of(context).popUntil((route) => route.isFirst);
    _compose(
      type: asked == QuickAction.income ? EntryType.income : EntryType.expense,
    ).ignore();
  }

  /// Says why the ledger refused a change; the screens already show what
  /// was kept instead.
  void _report() {
    final problem = widget.ledger.problem;
    final error = problem.value;
    if (error == null || !mounted) return;
    problem.value = null;
    showProblem(context, error);
  }

  /// Where back leads from the open page: a holding returns to 投資與股息.
  AppRoute? get _parent => _page?.parent;

  /// Opens [page] over the current tab, which back returns to.
  void _open(AppRoute page) => setState(() => _page = page);

  Future<void> _compose({
    EntryType type = EntryType.expense,
    Entry? entry,
    Entry? draft,
    Entry? refundOf,
    ComposeStart? start,
  }) async {
    final ledger = widget.ledger;
    // What each holding had realized, so a sale can say what it made.
    final realizedBefore = {
      for (final h in ledger.holdings.all) h.code: h.realized,
    };
    final result = await openComposer(
      context,
      ledger,
      editors: composerEditors,
      type: type,
      entry: entry,
      draft: draft,
      refundOf: refundOf,
      start: start,
      photos: widget.services.receipts,
      scan: widget.services.scanQr,
      brokerDiscount: ledger.settings.broker.discount,
      brokerMinimums: ledger.settings.broker.minimums,
    );
    if (result == null || !mounted) return;
    final (outcome, saved) = result;
    if (outcome == ComposeOutcome.refund) {
      await _compose(refundOf: saved);
      return;
    }
    if (outcome == ComposeOutcome.deleted) {
      deleteEntries(context, ledger, [saved]);
      return;
    }
    // A firmer knock when this put a budget over its allowance.
    ledger.budgetSpending.budgetService.overAfter(saved)
        ? Haptics.medium()
        : Haptics.light();
    // A new expense or income offers 再記一筆: the same again, on today,
    // to change what differs; anything else, to look at what was saved.
    final again =
        entry == null &&
        (saved.type == EntryType.expense || saved.type == EntryType.income) &&
        !saved.isRefund;
    final sold = saved.type == EntryType.sell ? saved.holding : null;
    final made = sold == null
        ? null
        : (ledger.holdings.all
                      .where((h) => h.code == sold)
                      .firstOrNull
                      ?.realized ??
                  0) -
              (realizedBefore[sold] ?? 0);
    final note = ShellWords.kept(
      updated: entry != null,
      realized: made == null || made == 0 ? null : ledger.orDots(signed(made)),
    );
    showNote(
      context,
      note,
      spoken: made == null
          ? null
          : ledger.readAloud(note, made, sense: AmountSense.gain),
      action: again ? ShellWords.recordAgain : ShellWords.look,
      onAction: again
          ? () => _compose(type: saved.type, draft: _again(saved))
          : () => _compose(entry: saved),
    );
  }

  /// A new entry like [saved]: its category, account, merchant, amount and
  /// tags, on today, without its note, receipt or instalments.
  Entry _again(Entry saved) => Entry(
    id: '',
    date: widget.ledger.today,
    type: saved.type,
    amount: saved.amount,
    account: saved.account,
    category: saved.category,
    merchant: saved.merchant,
    tags: saved.tags,
    parts: saved.parts,
    home: saved.home,
  );

  /// A page whose account is gone closes after this frame.
  Widget _gone() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _nav.back();
    });
    return const SizedBox.shrink();
  }

  /// A page under 更多.
  Widget _morePage(Ledger ledger, MoreDestination page) => switch (page) {
    MoreDestination.categories => CategoriesPage(ledger: ledger, nav: _nav),
    MoreDestination.tags => TagsPage(ledger: ledger, nav: _nav),
    MoreDestination.review => ReviewPage(ledger: ledger, nav: _nav),
    MoreDestination.settings => SettingsPage(
      ledger: ledger,
      nav: _nav,
      services: widget.services,
      modules: _modules,
    ),
  };

  Widget _body() {
    final page = _page;
    if (page != null) return _routed(widget.ledger, page);
    return switch (_tab) {
      _Tab.overview => OverviewPage(
        ledger: widget.ledger,
        nav: _nav,
        preferences: widget.services.preferences?.overview,
        summaryKey: _touring ? _summaryKey : null,
        onRecords: () => setState(() => _tab = _Tab.ledger),
        notice: overviewNotices(
          widget.services,
          widget.ledger,
          onAccounts: () => setState(() => _tab = _Tab.accounts),
          onSecurity: () =>
              _open(AppRoutes.settingsPart(SettingsDestination.security)),
          onBackup: () =>
              _open(AppRoutes.settingsPart(SettingsDestination.backup)),
        ),
      ),
      _Tab.ledger => EntriesPage(ledger: widget.ledger, nav: _nav),
      _Tab.accounts => AccountsPage(ledger: widget.ledger, nav: _nav),
      _Tab.more => MorePage(
        ledger: widget.ledger,
        nav: _nav,
        modules: _modules,
        book: LedgerBook(widget.ledger),
      ),
    };
  }

  /// The page [page] opens over the tabs.
  Widget _routed(Ledger ledger, AppRoute page) => switch (page) {
    // Gone, such as after a restore: back to the tab.
    AccountRoute(:final id) when !ledger.accounts.contains(id) => _gone(),
    // An account a module draws the page of (money paid for someone,
    // loans, cards), wherever it is opened from.
    AccountRoute(:final id)
        when _modules.accountPage(ledger.account(id).kind) != null =>
      _modules.build(
            ledger,
            _nav,
            _modules.accountPage(ledger.account(id).kind)!,
            id,
          ) ??
          _gone(),
    ModuleRoute(page: final key, :final id) =>
      _modules.build(ledger, _nav, key, id) ?? _gone(),
    AccountRoute(:final id) => AccountPage(
      key: ValueKey(page),
      ledger: ledger,
      nav: _nav,
      accountId: id,
    ),
    TagRoute(:final name, :final merchant) => TagPage(
      key: ValueKey(page),
      ledger: ledger,
      nav: _nav,
      name: name,
      merchant: merchant,
    ),
    SettingsRoute(:final part, :final sought) => SettingsPage(
      key: ValueKey(page),
      ledger: ledger,
      nav: _nav,
      services: widget.services,
      part: part,
      sought: sought,
      modules: _modules,
    ),
    MerchantsRoute() => TagsPage(ledger: ledger, nav: _nav, merchants: true),
    SectionRoute(:final section) => _morePage(ledger, section),
  };

  @override
  Widget build(BuildContext context) {
    widget.services.onPlace?.call(_page);
    // Back on 首頁 with no page open leaves the app as home does: it stays
    // open behind, so coming back within the auto-lock time needs no
    // unlocking. Where the app cannot be put behind, back closes it.
    final first = _page == null && _tab == _Tab.overview;
    final leave = widget.services.leave;
    return PopScope(
      canPop: first && leave == null,
      onPopInvokedWithResult: (popped, _) {
        if (popped) return;
        if (first) {
          leave?.call().ignore();
          return;
        }
        setState(() {
          if (_page != null) {
            _page = _parent;
          } else {
            _tab = _Tab.overview;
          }
        });
      },
      child: Stack(
        children: [
          Positioned.fill(child: _frame()),
          if (_touring) Positioned.fill(child: _tour()),
        ],
      ),
    );
  }

  Widget _frame() {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: AnimatedSwitcher(
          duration: Motion.of(context, Motion.medium1),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          // Only the page coming in is drawn: the one going out fading
          // under it leaves its words as a ghost.
          layoutBuilder: (current, previous) => current ?? const SizedBox(),
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween(
                begin: const Offset(0, 0.03),
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          ),
          child: KeyedSubtree(key: ValueKey((_tab, _page)), child: _body()),
        ),
      ),
      bottomNavigationBar: _BottomBar(
        tab: _tab,
        onTab: (tab) {
          if (tab != _tab || _page != null) Haptics.selection();
          setState(() {
            _tab = tab;
            _page = null;
          });
        },
        onRecord: () => _compose(),
        recordKey: _recordKey,
        moreKey: _moreKey,
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.tab,
    required this.onTab,
    required this.onRecord,
    this.recordKey,
    this.moreKey,
  });

  final _Tab tab;
  final ValueChanged<_Tab> onTab;
  final VoidCallback onRecord;

  /// The 記一筆 button and the 更多 tab, for the tour to find.
  final GlobalKey? recordKey;
  final GlobalKey? moreKey;

  static const _items = [
    (_Tab.overview, Glyph.overview, ShellWords.overview),
    (_Tab.ledger, Glyph.records, Words.records),
    (_Tab.accounts, Glyph.wallet, Words.account),
    (_Tab.more, Glyph.other, ShellWords.more),
  ];

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.panel,
        border: Border(top: rowRule),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 58,
          child: Row(
            children: [
              for (final (i, (item, icon, label)) in _items.indexed) ...[
                if (i == 2) Expanded(child: Center(child: _record())),
                Expanded(child: _tabButton(context, item, icon, label)),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// 記一筆: the round accent button in the middle of the bar.
  Widget _record() => Tooltip(
    message: Words.record,
    child: Pressable(
      depth: 0.9,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: AppColors.accentGlow,
              blurRadius: 12,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Material(
          color: AppColors.accent,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () {
              Haptics.light();
              onRecord();
            },
            child: SizedBox(
              key: recordKey,
              width: 50,
              height: 50,
              child: const Center(
                child: GlyphIcon(
                  Glyph.add,
                  color: AppColors.onAccent,
                  weight: 2,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  /// The tab for [item], a tap going to it.
  Widget _tabButton(
    BuildContext context,
    _Tab item,
    Glyph icon,
    String label,
  ) => InkResponse(
    key: Keys.tab(label),
    onTap: () => onTab(item),
    highlightColor: Colors.transparent,
    hoverColor: Colors.transparent,
    child: Center(
      child: KeyedSubtree(
        key: item == _Tab.more ? moreKey : null,
        child: _tabMark(context, icon, label, chosen: item == tab),
      ),
    ),
  );

  /// A tab's icon over its name, the chosen one larger and in the accent.
  Widget _tabMark(
    BuildContext context,
    Glyph icon,
    String label, {
    required bool chosen,
  }) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      AnimatedScale(
        scale: chosen ? 1.12 : 1,
        duration: Motion.of(context, Motion.short4),
        curve: Curves.easeOutBack,
        child: GlyphIcon(
          icon,
          color: chosen ? AppColors.accent : AppColors.muted,
          tinted: chosen,
        ),
      ),
      const SizedBox(height: Space.half),
      Text(
        label,
        style: TextStyle(
          fontSize: TextSize.caption,
          color: chosen ? AppColors.accent : AppColors.muted,
          fontWeight: chosen ? FontWeight.w700 : FontWeight.w400,
        ),
      ),
    ],
  );
}
