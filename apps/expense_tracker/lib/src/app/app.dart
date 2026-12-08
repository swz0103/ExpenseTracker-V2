import 'package:design/words/words.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'package:design/feedback.dart';
import 'package:design/haptics.dart';
import 'package:design/theme.dart';

import '../core/platform/preferences.dart';
import '../core/platform/preference_choices.dart';
import '../core/widgets/privacy_cover.dart';

/// The app shell: the theme, light or dark, the scrolling and [home].
class ExpenseApp extends StatefulWidget {
  const ExpenseApp({
    super.key,
    this.home,
    this.frame,
    this.preferences,
    this.cover = false,
    this.systemHides,
    this.navigatorKey,
  });

  final Widget? home;

  /// The key of the navigator every route, sheet and dialog lives in. A
  /// new key replaces the navigator and all of them at once, as the lock
  /// gate does when a ledger closes.
  final GlobalKey<NavigatorState>? navigatorKey;

  /// Wraps every route, as the web preview's phone frame does.
  final TransitionBuilder? frame;

  /// Colours and taps felt; the defaults when none.
  final Preferences? preferences;

  /// Blurs every screen, sheets and dialogs included, while the app is
  /// off the screen: on a phone, for the recent apps list.
  final bool cover;

  /// Whether the phone keeps the app out of the recent apps list itself;
  /// then [cover] is not needed and nothing is blurred.
  final Future<bool> Function()? systemHides;

  @override
  State<ExpenseApp> createState() => _ExpenseAppState();
}

class _ExpenseAppState extends State<ExpenseApp> with WidgetsBindingObserver {
  /// The colours and taps chosen, followed apart from the other settings.
  Listenable? _look;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _look = widget.preferences?.watch(const {PreferenceTopic.look})
      ?..addListener(_follow);
    _follow(first: true);
  }

  @override
  void dispose() {
    _look?.removeListener(_follow);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() => _follow();

  /// Applies the person's choices. A change of colours draws every screen
  /// again in place, so nothing open is lost (see [Shade.show]).
  void _follow({bool first = false}) {
    final preferences = widget.preferences;
    final vibration = preferences?.vibration ?? Vibration.standard;
    Haptics.on = vibration != Vibration.off;
    Haptics.strong = vibration == Vibration.standard;
    final system =
        WidgetsBinding.instance.platformDispatcher.platformBrightness ==
        Brightness.dark;
    final dark = switch (preferences?.appearance ?? Appearance.system) {
      Appearance.system => system,
      Appearance.light => false,
      Appearance.dark => true,
    };
    if (first) {
      Shade.dark = dark;
      return;
    }
    if (dark == Shade.dark) return;
    Shade.show(dark: dark);
    // The Material theme and the status bar follow on the next build.
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final dark = Shade.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: MaterialApp(
        title: Words.appName,
        navigatorKey: widget.navigatorKey,
        scaffoldMessengerKey: appMessenger,
        debugShowCheckedModeBanner: false,
        // Every word the framework shows is Traditional Chinese, as the
        // app's own are.
        locale: const Locale.fromSubtags(
          languageCode: 'zh',
          scriptCode: 'Hant',
          countryCode: 'TW',
        ),
        supportedLocales: const [
          Locale.fromSubtags(
            languageCode: 'zh',
            scriptCode: 'Hant',
            countryCode: 'TW',
          ),
        ],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: appTheme(),
        // No scroll bar (on the web one would cover the amounts), and a
        // list stops at its end: no stretch or bounce, as a web page would
        // do.
        scrollBehavior: const MaterialScrollBehavior().copyWith(
          scrollbars: false,
          overscroll: false,
          physics: const ClampingScrollPhysics(),
        ),
        builder: (context, child) {
          final framed =
              widget.frame?.call(context, child) ??
              child ??
              const SizedBox.shrink();
          return widget.cover
              ? PrivacyCover(systemHides: widget.systemHides, child: framed)
              : framed;
        },
        home:
            widget.home ??
            const Scaffold(body: Center(child: Text(Words.appName))),
      ),
    );
  }
}
