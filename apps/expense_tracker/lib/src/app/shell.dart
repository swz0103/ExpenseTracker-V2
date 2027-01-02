import 'dart:async';

import 'package:flutter/material.dart';
import 'package:design/edit_guard.dart';
import 'package:design/haptics.dart';
import 'package:design/motion.dart';
import 'package:ledger_budgets/ledger_budgets.dart';

import '../features/entries/forms/composer.dart';
import '../features/entries/forms/composer_state.dart' show ComposerState;
import 'composer_editors.dart';
import '../core/ledger/ledger.dart';
import '../core/widgets/problem_note.dart';
import '../core/messages/trade_messages.dart' show AppearanceTopics;
import '../core/platform/preference_choices.dart' show WidgetFigures;
import '../core/platform/quick_action.dart';
import '../core/widgets/tour.dart';
import 'phone_broker.dart';
import 'platform_services.dart';
import '../features/accounts/ui/account_page.dart';
import '../features/accounts/ui/accounts.dart';
import '../features/tags/ui/tag_page.dart';
import '../features/tags/ui/tags_page.dart';
import '../features/entries/ui/entries_page.dart';
import 'more_page.dart';
import '../core/navigation/back_first.dart';
import '../core/navigation/nav.dart';
import '../features/overview/ui/overview.dart';
import 'recap_row.dart';
import 'search_everything.dart';
import 'settings_page.dart';
import 'shell_pages.dart';
import 'shell_stops.dart';
import 'start_steps.dart';
import 'between_frames.dart';
import 'bottom_bar.dart';
import 'inbox_button.dart';
import 'module_pages.dart';
import 'kept_note.dart';

/// The app frame: the page, and 首頁、紀錄、記一筆、帳戶、更多 along the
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
  var _tab = HomeTab.overview;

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
    stops: shellStops(record: _recordKey, summary: _summaryKey, more: _moreKey),
  );

  /// What the modules add to the screens.
  late final _modules = ModulePages.served(widget.services);

  late final Nav _nav = Nav(
    open: _open,
    back: () => setState(() => _page = _parent),
    compose: _compose,
    composeOn: (day) => _compose(day: day),
    showEntry: (entry) => _compose(entry: entry),
    changeEntry: (entry, start) => _compose(entry: entry, start: start),
    market: widget.services.market,
    saveFile: widget.services.backupManager?.exportBytes,
    backSteps: _backSteps,
  );

  /// What the page open closes first on a press of the system back.
  final _backSteps = BackSteps();

  @override
  void initState() {
    super.initState();
    widget.ledger.problem.addListener(_report);
    _bringBrokerIntoBook();
    _brokerWatch.addListener(_bringBrokerIntoBook);
    widget.services.quick?.addListener(_quickAction);
    // An action the app was opened with waits for the first frame; so
    // does answering every stock's holdings, a step between frames, which
    // the first sale save would otherwise pay for, then the
    // search text, which the first letter typed would, then the
    // records 更多 counts, which opening it would.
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

  /// Keeps the book's broker terms and the phone's copy in step.
  late final _phoneBroker = PhoneBroker(
    widget.ledger,
    widget.services.preferences?.app,
  );
  void _bringBrokerIntoBook() => _phoneBroker.keepInStep();

  /// Follows the book's settings only: they change, or the book is read
  /// again; an entry saved does not tell it.
  late final _brokerWatch = widget.ledger.settings.changes;

  @override
  void dispose() {
    _betweenFrames.stop();
    widget.services.quick?.removeListener(_quickAction);
    _brokerWatch.removeListener(_bringBrokerIntoBook);
    widget.ledger.problem.removeListener(_report);
    super.dispose();
  }

  void _quickAction() => unawaited(_openAsked());

  /// The form of 記一筆 opened last from here, while it is open.
  GlobalKey<ComposerState>? _form;

  /// Opens what a shortcut, the widget or a notification asked for, once:
  /// the composer, 預算管理, or 桌面小工具's choice of figures. Nothing half
  /// written goes for it: a new entry of the kind asked for stays as it
  /// is, one of another kind is put aside (暫存), and any other form with
  /// changes is asked about first.
  Future<void> _openAsked() async {
    final quick = widget.services.quick;
    final asked = quick?.value;
    if (quick == null || asked == null || !mounted) return;
    quick.value = null;
    final navigator = Navigator.of(context);
    final form = _form?.currentState;
    if (form?.halfWritten case final written? when form != null) {
      final kind = switch (asked) {
        QuickAction.expense => ComposeMode.expense,
        QuickAction.income => ComposeMode.income,
        QuickAction.budgets || QuickAction.figures => null,
      };
      if (written == kind) return;
      final sheet = ModalRoute.of(form.context);
      if (!await EditGuard.leaveAll(navigator, downTo: sheet)) return;
      if (form.mounted) form.putAside();
    }
    if (!await EditGuard.leaveAll(navigator) || !mounted) return;
    switch (asked) {
      case QuickAction.expense:
        _compose().ignore();
      case QuickAction.income:
        _compose(type: EntryType.income).ignore();
      case QuickAction.budgets:
        _open(AppRoutes.budgets);
      case QuickAction.figures:
        _widgetFigures();
    }
  }

  /// From a widget that shows no figure: to the choice of them, marked;
  /// with one chosen, it is 隱藏金額 that hides them, and its eye is on 首頁.
  void _widgetFigures() {
    final chosen = widget.services.preferences?.overview.widgetFigures;
    if (chosen != WidgetFigures.off) {
      setState(() {
        _page = null;
        _tab = HomeTab.overview;
      });
      return;
    }
    _open(
      AppRoutes.settingsPart(
        SettingsDestination.appearance,
        sought: AppearanceTopics.homeWidget,
      ),
    );
  }

  /// Says why the ledger refused a change; the screens already show what
  /// was kept instead.
  void _report() {
    final problem = widget.ledger.problem;
    final error = problem.value;
    if (error == null || !mounted) return;
    problem.value = null;
    showProblem(context, error, figures: !widget.ledger.amounts.hidden);
  }

  /// Where back leads from the open page: a holding returns to 投資與股息.
  AppRoute? get _parent => _page?.parent;

  /// Opens [page] over the current tab, which back returns to.
  void _open(AppRoute page) => setState(() => _page = page);

  Future<void> _compose({
    EntryType type = EntryType.expense,
    Entry? entry,
    Entry? draft,
    DateTime? day,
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
      key: _form = GlobalKey<ComposerState>(),
      editors: composerEditors,
      type: type,
      entry: entry,
      draft: draft,
      day: day,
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
      tellGone(context, ledger, saved);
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
    tellKept(
      context,
      ledger,
      saved,
      updated: entry != null,
      again: again,
      made: made,
      onAgain: () =>
          _compose(type: saved.type, draft: sameAgain(saved, ledger.today)),
      onLook: () => _compose(entry: saved),
    );
  }

  /// A page whose account is gone closes after this frame.
  Widget _gone() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _nav.back();
    });
    return const SizedBox.shrink();
  }

  Widget _body() {
    final page = _page;
    if (page != null) return _routed(widget.ledger, page);
    return switch (_tab) {
      HomeTab.overview => OverviewPage(
        ledger: widget.ledger,
        nav: _nav,
        preferences: widget.services.preferences?.overview,
        summaryKey: _touring ? _summaryKey : null,
        lead: RecapRow.of(
          widget.services.preferences?.overview,
          widget.ledger,
          _nav,
        ),
        inbox: InboxButton(widget.ledger, onOpen: _inbox),
        onRecords: () => setState(() => _tab = HomeTab.ledger),
        notice: overviewNotices(
          widget.services,
          widget.ledger,
          nav: _nav,
          onAccounts: () => setState(() => _tab = HomeTab.accounts),
        ),
        foot: overviewStart(
          widget.services,
          widget.ledger,
          nav: _nav,
          onAccounts: () => setState(() => _tab = HomeTab.accounts),
        ),
      ),
      HomeTab.ledger => EntriesPage(ledger: widget.ledger, nav: _nav),
      HomeTab.accounts => AccountsPage(ledger: widget.ledger, nav: _nav),
      HomeTab.more => MorePage(
        ledger: widget.ledger,
        nav: _nav,
        modules: _modules,
        book: _modules.bookOf(widget.ledger),
      ),
    };
  }

  void _inbox() => _nav.open(AppRoutes.captures);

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
    ModuleRoute(page: final key, :final id, :final from) =>
      _modules.build(ledger, _nav, key, id, from: from) ?? _gone(),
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
    SearchRoute() => SearchEverything(
      ledger: ledger,
      nav: _nav,
      services: widget.services,
      modules: _modules,
      start: page,
    ),
    RecordsRoute(:final search) => EntriesPage(
      ledger: ledger,
      nav: _nav,
      search: search,
    ),
    FoundRoute(page: final found) => _routed(ledger, found),
    SectionRoute(:final section) => sectionPage(
      ledger,
      _nav,
      section,
      services: widget.services,
      modules: _modules,
    ),
    NetWorthRoute() => netWorthPage(
      ledger,
      _nav,
      widget.services.preferences?.accounts,
    ),
  };

  @override
  Widget build(BuildContext context) {
    widget.services.onPlace?.call(_page);
    // Back on 首頁 with no page open leaves the app as home does: it stays
    // open behind, so coming back within the auto-lock time needs no
    // unlocking. Where the app cannot be put behind, back closes it.
    final first = _page == null && _tab == HomeTab.overview;
    final leave = widget.services.leave;
    return PopScope(
      canPop: first && leave == null,
      onPopInvokedWithResult: (popped, _) {
        // The tour hears the press too, and ends by it.
        if (popped || _touring || _backSteps.take()) return;
        if (first) {
          leave?.call().ignore();
          return;
        }
        setState(() {
          if (_page != null) {
            _page = _parent;
          } else {
            _tab = HomeTab.overview;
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
      bottomNavigationBar: BottomBar(
        // 紀錄 opened on a search is 紀錄 all the same.
        tab: switch (_page) {
          FoundRoute(page: RecordsRoute()) => HomeTab.ledger,
          _ => _tab,
        },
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
