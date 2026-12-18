import '../support/layout_checks.dart';

/// Every place on a small phone (320 dp); at 100% its tap targets as well
/// (accessibility_test.dart's rules, review 159 R159-3).
void main() => layoutTests(320.0, tapTargets: true);
