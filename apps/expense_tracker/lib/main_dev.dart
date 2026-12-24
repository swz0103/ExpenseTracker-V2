import 'package:flutter/foundation.dart' show kReleaseMode;

import 'main.dart' show startApp;
import 'src/app/demo/sample_book.dart';

/// The test app (D219): the app itself, on a phone, with a made-up book in
/// it the first time it is opened, so every page has something to show.
/// Built as `flutter build apk --profile -t lib/main_dev.dart`, it stands
/// beside the app people use (its id ends in `.dev`, D218). A release
/// build of it, which would have the id people have installed, makes
/// nothing up.
Future<void> main() => startApp(prepare: kReleaseMode ? null : makeSampleBook);
