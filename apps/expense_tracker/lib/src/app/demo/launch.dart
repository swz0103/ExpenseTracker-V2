import 'dart:convert';

import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:design/words/words.dart';
import 'package:flutter/material.dart';

import '../../core/ledger/ledger.dart';

import 'package:design/app_mark.dart';
import 'package:design/theme.dart';

import '../saved_choices.dart';
import '../../core/messages/preview_messages.dart';
import '../../core/platform/preference_choices.dart';
import '../../core/platform/quick_action.dart';
import '../../features/lock/ui/views/opening.dart';
import '../../features/lock/ui/views/unlock_view.dart';
import '../../features/lock/ui/views/welcome_view.dart';
import '../../features/overview/model/home_widget.dart';
import '../../features/overview/forms/widget_day_face.dart';
import '../../features/overview/forms/widget_face.dart';
import '../../features/reminders/model/inbox_apply.dart';
import '../../core/messages/reminder_messages.dart';
import '../../core/messages/usual_name.dart';
import '../inbox_book.dart';
import '../platform_services.dart';
import '../shell.dart';
import 'preview_services.dart';
import 'seed.dart';
import 'seed_lottery.dart';

import 'package:design/display/date.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/motion.dart';

import '../../features/overview/ui/overview.dart' show widgetBookOf;

/// How the preview's app opens, as a real one would for each person: a
/// ledger without a password goes straight in, one with a password asks
/// for it, and the very first time shows the welcome.
enum PreviewStart {
  plain(PreviewWords.plain),
  password(PreviewWords.password),
  first(PreviewWords.first);

  const PreviewStart(this.label);

  final String label;
}

/// The web preview from the phone's home screen on: the app's icon and
/// its home-screen widget 本月概況 at full size and one row high, the opening
/// animation, the lock screen when there is one, then the app. The bar at
/// the bottom goes back home, as the phone's gesture does.
class PreviewLaunch extends StatefulWidget {
  const PreviewLaunch({super.key, required this.preferences});

  final SavedChoices preferences;

  @override
  State<PreviewLaunch> createState() => _PreviewLaunchState();
}

enum _Stage { home, splash, lock, app }

class _PreviewLaunchState extends State<PreviewLaunch> {
  /// What the phone would do, in memory (preview_services.dart).
  late final _stand = previewServices(
    widget.preferences,
    ledger: () => _ledger,
  );

  var _stage = _Stage.home;
  var _start = PreviewStart.plain;

  /// The made-up book, kept while the app is closed and opened again.
  var _ledger = previewLedger();

  /// [_ledger] is the empty one 建立新帳本 made, not the made-up book.
  var _empty = false;

  /// What a widget's button asked for, taken by the app once open.
  final _quick = ValueNotifier<QuickAction?>(null);
  final _password = TextEditingController();
  String? _problem;

  /// Started once: the welcome comes the first time only.
  var _started = false;

  /// The app's tour, right after 建立新帳本.
  var _tour = false;

  @override
  void dispose() {
    _quick.dispose();
    _password.dispose();
    super.dispose();
  }

  /// What was last recorded with a tap on 一鍵記, told on the widgets
  /// until the app is opened; on a phone it waits in the inbox till then,
  /// where here the open book takes it at once, by the same way in.
  WidgetTap? _tapped;
  var _taps = 0;

  void _record(String entry) {
    final outcome = applyInbox([
      (
        name: 'preview-${_taps++}.json',
        plain: utf8.encode(
          jsonEncode({
            'kind': 'again',
            'entry': entry,
            'day': BusinessDate.of(_ledger.today).toString(),
          }),
        ),
      ),
    ], inboxBookOf(_ledger));
    final undo = outcome.takeBack;
    if (undo == null) return;
    final one = outcome.recorded.single;
    setState(
      () => _tapped = (
        line: ReminderMessages.recorded(
          usualName(
            one,
            currency: _ledger.account(one.account).currency,
            hidden: _ledger.amounts.hidden,
          ),
        ),
        undo: () => setState(() {
          undo();
          _tapped = null;
        }),
      ),
    );
  }

  void _open({QuickAction? quick}) {
    _tapped = null;
    _quick.value = quick;
    _tour = false;
    _password.clear();
    _problem = null;
    // The very first time, the welcome plays the opening itself.
    final first = _start == PreviewStart.first && !_started;
    setState(() => _stage = first ? _Stage.lock : _Stage.splash);
  }

  /// After the opening: the lock screen when there is a password.
  void _opened() {
    if (!mounted || _stage != _Stage.splash) return;
    setState(() {
      _stage = _start == PreviewStart.password ? _Stage.lock : _Stage.app;
    });
  }

  void _home() => setState(() => _stage = _Stage.home);

  @override
  Widget build(BuildContext context) {
    final screen = switch (_stage) {
      _Stage.home => _HomeScreen(
        ledger: _ledger,
        start: _start,
        onStart: (start) => setState(() {
          _start = start;
          // 第一次 starts a fresh book, as a new phone would.
          if (start == PreviewStart.first || _empty) {
            _started = false;
            _empty = false;
            _ledger = previewLedger();
          }
        }),
        onOpen: _open,
        tapped: _tapped,
        onRecord: _record,
      ),
      _Stage.splash => LockSplash(onDone: _opened),
      _Stage.lock => Scaffold(
        backgroundColor: AppColors.paper,
        body: SafeArea(child: _lock()),
      ),
      _Stage.app => AppShell(
        ledger: _ledger,
        tour: _tour,
        services: PlatformServices(
          preferences: widget.preferences,
          notifier: _stand.notifier,
          privacy: _stand.privacy,
          market: _stand.market,
          backupManager: _stand.backupManager,
          captures: _stand.captures,
          rates: _stand.rates,
          sample: previewLedger,
          quick: _quick,
        ),
      ),
    };
    // On a phone's browser there is no gesture bar of the system's: the
    // app keeps room at its foot for the one drawn over it.
    final media = MediaQuery.of(context);
    final foot = media.padding.bottom;
    return Stack(
      children: [
        Positioned.fill(
          child: MediaQuery(
            data: _stage == _Stage.home || foot >= _HomeHandle.height
                ? media
                : media.copyWith(
                    padding: media.padding.copyWith(bottom: _HomeHandle.height),
                    viewPadding: media.viewPadding.copyWith(
                      bottom: _HomeHandle.height,
                    ),
                  ),
            child: AnimatedSwitcher(
              // Exception to motion: the web preview's own launcher.
              duration: Motion.medium1,
              child: KeyedSubtree(key: ValueKey(_stage), child: screen),
            ),
          ),
        ),
        if (_stage != _Stage.home)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _HomeHandle(onTap: _home),
          ),
      ],
    );
  }

  Widget _lock() {
    if (_start == PreviewStart.first && !_started) {
      return WelcomeView(
        busy: false,
        // A new book, as on a new phone: empty, its first steps to show.
        onStart: () => setState(() {
          _started = true;
          _tour = true;
          _ledger = emptyLedger();
          _empty = true;
          _stage = _Stage.app;
        }),
        onRestore: () => setState(() {
          _started = true;
          _stage = _Stage.app;
        }),
      );
    }
    void submit() {
      if (_password.text.isEmpty) {
        setState(() => _problem = PreviewWords.anyPassword);
        return;
      }
      setState(() => _stage = _Stage.app);
    }

    return UnlockView(
      password: _password,
      busy: false,
      onSubmit: submit,
      onRecovery: () => setState(() => _stage = _Stage.app),
      onDevice: () => setState(() => _stage = _Stage.app),
      problem: _problem,
      arrive: true,
    );
  }
}

/// The phone's gesture bar: a tap goes back to the home screen.
class _HomeHandle extends StatelessWidget {
  const _HomeHandle({required this.onTap});

  final VoidCallback onTap;

  /// The least room it takes at the foot of the screen.
  static const height = 14.0;

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.paddingOf(context).bottom;
    return Semantics(
      button: true,
      label: PreviewWords.home,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          height: inset > height ? inset : height,
          child: Center(
            child: Container(
              width: 120,
              height: 5,
              decoration: BoxDecoration(
                color: const Color(0x99000000),
                borderRadius: BorderRadius.circular(Radii.extraSmall),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A home screen: the time, the widget at two sizes, a row of other apps and the
/// app's icon; under them, which way the preview's app opens.
class _HomeScreen extends StatelessWidget {
  const _HomeScreen({
    required this.ledger,
    required this.start,
    required this.onStart,
    required this.onOpen,
    required this.tapped,
    required this.onRecord,
  });

  final WidgetTap? tapped;
  final ValueChanged<String> onRecord;

  final Ledger ledger;
  final PreviewStart start;
  final ValueChanged<PreviewStart> onStart;
  final void Function({QuickAction? quick}) onOpen;

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    final snapshot = widgetSnapshot(
      widgetBookOf(ledger),
      WidgetFigures.amounts,
      listsUsual: true,
    );
    const white = TextStyle(
      color: Colors.white,
      decoration: TextDecoration.none,
    );
    return Material(
      type: MaterialType.transparency,
      child: _wallpaper(padding, snapshot, white),
    );
  }

  Widget _wallpaper(
    EdgeInsets padding,
    Map<String, Object?>? snapshot,
    TextStyle white,
  ) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF5E7F86), Color(0xFF8BA79A), Color(0xFFC9B99A)],
        ),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          Space.s5,
          padding.top + Space.s6,
          Space.s5,
          padding.bottom + Space.s4,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '9:41',
              style: white.copyWith(
                fontSize: TextSize.display,
                fontWeight: FontWeight.w300,
              ),
            ),
            Text(
              formatMMMd(ledger.today),
              style: white.copyWith(fontSize: TextSize.title),
            ),
            const SizedBox(height: Space.s6),
            Expanded(child: _widgets(snapshot)),
            const SizedBox(height: Space.s4),
            _dock(),
            const SizedBox(height: Space.s4),
            ..._starts(white),
          ],
        ),
      ),
    );
  }

  /// Every widget there is, one under the other, as many as fit; the
  /// rest by scrolling.
  Widget _widgets(Map<String, Object?>? snapshot) {
    void expense() => onOpen(quick: QuickAction.expense);
    void income() => onOpen(quick: QuickAction.income);
    // With no figure to show, where they are chosen.
    void open() => onOpen(quick: snapshot == null ? QuickAction.figures : null);
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        CombinedFace(
          snapshot: snapshot,
          tapped: tapped,
          onOpen: open,
          onExpense: expense,
          onIncome: income,
          onRecord: onRecord,
        ),
        const SizedBox(height: Space.s4),
        WidgetFace(
          snapshot: snapshot,
          onOpen: open,
          onExpense: expense,
          onIncome: income,
        ),
        const SizedBox(height: Space.s4),
        UsualFace(snapshot: snapshot, tapped: tapped, onRecord: onRecord),
        const SizedBox(height: Space.s4),
        WidgetRow(
          snapshot: snapshot,
          onOpen: open,
          onExpense: expense,
          onIncome: income,
        ),
        const SizedBox(height: Space.s4),
        FractionallySizedBox(
          widthFactor: 0.5,
          alignment: Alignment.centerLeft,
          child: TodayFace(
            snapshot: snapshot,
            onOpen: () => onOpen(
              quick: snapshot == null
                  ? QuickAction.figures
                  : QuickAction.budgets,
            ),
          ),
        ),
      ],
    );
  }

  /// A row of other apps and this one's icon.
  Widget _dock() => Row(
    mainAxisAlignment: MainAxisAlignment.spaceAround,
    children: [
      const _OtherApp(Icons.call_outlined, PreviewWords.phone),
      const _OtherApp(Icons.chat_bubble_outline, PreviewWords.messages),
      const _OtherApp(Icons.photo_camera_outlined, PreviewWords.camera),
      _AppIcon(onTap: () => onOpen()),
    ],
  );

  /// Preview only: which person's phone this is, as a choice of how the
  /// app opens, with a line saying so.
  List<Widget> _starts(TextStyle white) => [
    Center(
      child: SegmentedButton<PreviewStart>(
        segments: [
          for (final s in PreviewStart.values)
            ButtonSegment(value: s, label: Text(s.label)),
        ],
        selected: {start},
        showSelectedIcon: false,
        onSelectionChanged: (picked) => onStart(picked.first),
        style: SegmentedButton.styleFrom(
          backgroundColor: const Color(0x33FFFFFF),
          foregroundColor: Colors.white,
          selectedBackgroundColor: Colors.white,
          selectedForegroundColor: Colors.black87,
          side: const BorderSide(color: Color(0x66FFFFFF)),
        ),
      ),
    ),
    const SizedBox(height: Space.s2),
    Text(
      PreviewWords.pickStart,
      textAlign: TextAlign.center,
      style: white.copyWith(
        fontSize: TextSize.caption,
        color: const Color(0xCCFFFFFF),
      ),
    ),
  ];
}

/// The app's own icon and name; a tap opens it.
class _AppIcon extends StatelessWidget {
  const _AppIcon({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: Words.appName,
      child: GestureDetector(
        onTap: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(Radii.large),
              child: const AppMark(size: 60),
            ),
            const SizedBox(height: Space.s2),
            const Text(
              Words.appName,
              style: TextStyle(
                color: Colors.white,
                fontSize: TextSize.caption,
                decoration: TextDecoration.none,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Another app on the home screen, for its look only.
class _OtherApp extends StatelessWidget {
  const _OtherApp(this.icon, this.name);

  final IconData icon;
  final String name;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              color: const Color(0x33FFFFFF),
              borderRadius: BorderRadius.circular(Radii.large),
            ),
            child: Icon(icon, color: Colors.white, size: 28),
          ),
          const SizedBox(height: Space.s2),
          Text(
            name,
            style: const TextStyle(
              color: Colors.white,
              fontSize: TextSize.caption,
              decoration: TextDecoration.none,
            ),
          ),
        ],
      ),
    );
  }
}
