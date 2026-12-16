import '../support/layout_checks.dart';

/// Every place on a common phone (360 dp), light, at 100%, 130% and 150%;
/// at 100% its tap targets and the contrast of its words as well
/// (accessibility_test.dart's rules, review 159 R159-3). Dark and
/// Android's 200% are layout_common_dark_test.dart, so the two run side
/// by side.
void main() =>
    layoutTests(360.0, android200: false, tapTargets: true, contrast: true);
