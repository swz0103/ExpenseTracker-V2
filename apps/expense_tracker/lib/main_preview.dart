import 'package:flutter/widgets.dart';

import 'src/app/app.dart';
import 'src/app/bundled_licenses.dart';
import 'src/app/demo/launch.dart';

import 'package:design/phone_frame.dart';

import 'src/app/saved_choices.dart';

/// The web preview: the interface over made-up data in memory, never the
/// encrypted ledger, shown at phone size on a wide screen, from the
/// phone's home screen on (its icon and widgets, the opening, the lock).
/// Built with `flutter build web -t lib/main_preview.dart`.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // 關於 › 開源授權 lists what Flutter does not find itself.
  BundledLicenses.register();
  // Colours and taps are chosen in memory, for this visit only.
  final preferences = SavedChoices();
  runApp(
    ExpenseApp(
      preferences: preferences.app,
      home: PreviewLaunch(preferences: preferences),
      frame: (context, child) => PhoneFrame(child: child ?? const SizedBox()),
    ),
  );
}
