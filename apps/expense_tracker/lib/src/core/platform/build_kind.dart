import 'package:flutter/foundation.dart' show kReleaseMode;

/// Whether this build says anything of 診斷: 關於's row and what a failure
/// adds of where its details are. The app people use (a release) says
/// nothing of it (2026-12-25): the log is still kept, and a long press on
/// 關於's version opens it, for when a fault is to be looked into. The
/// test app (a profile build), debug builds and tests show it.
const diagnosticsShown = !kReleaseMode;
