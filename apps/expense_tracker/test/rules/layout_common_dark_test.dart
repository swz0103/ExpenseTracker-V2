import '../support/layout_checks.dart';

/// Every place on a common phone (360 dp) in dark, at 100% and 150%, at
/// 100% with the contrast of its words as well (accessibility_test.dart's
/// rule, review 55 #5); and in light at Android's own 200%. Split from
/// layout_common_test.dart, so the two run side by side (review 159
/// R159-3).
void main() => layoutTests(
  360.0,
  dark: const [true],
  texts: const [1.0, 1.5],
  contrast: true,
);
