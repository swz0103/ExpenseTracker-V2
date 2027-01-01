import 'dart:async';

import 'package:design/design_system.dart';
import 'package:design/theme.dart';
import 'package:flutter/widgets.dart';

import '../calc/rate_days.dart';
import '../model/rates_book.dart';
import '../model/words.dart';

/// Under 匯率's cards and under 走勢: whose rate of [code] these [days]
/// give and of when, the same words on both; nothing with no rate.
class RateFoot extends StatelessWidget {
  const RateFoot({super.key, required this.days, required this.code});

  final RateDays days;
  final String code;

  @override
  Widget build(BuildContext context) => switch (days.whenOf(code)) {
    null => const SizedBox.shrink(),
    (:final day, :final at) => Sentence(
      RateWords.foot(day, at: at?.toLocal()),
      style: mutedCaption,
    ),
  };
}

/// Looks for the rates again each time the app is come back to, for a page
/// that shows them: one left open stood on those it had opened with. Let
/// go with the page.
AppLifecycleListener lookAgainOnReturn(RatesBook book) =>
    AppLifecycleListener(onResume: () => unawaited(book.fetch()));
