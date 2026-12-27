import '../support/layout_checks.dart';

/// Every place on a small phone (320 dp); at 100% its tap targets as well
/// (accessibility_test.dart's rules).
void main() => layoutTests(320.0, tapTargets: true);
