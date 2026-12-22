import 'package:flutter/widgets.dart';

import 'package:design/glyphs.dart';

import '../core/messages/tour_messages.dart';
import '../core/widgets/tour.dart';

/// The places the tour of a ledger just started lights, in order:
/// 記一筆 ([record]), the month's figures ([summary]) and 更多 ([more]).
List<TourStop> shellStops({
  required GlobalKey record,
  required GlobalKey summary,
  required GlobalKey more,
}) => [
  TourStop(
    target: record,
    round: true,
    pad: 10,
    glyph: Glyph.add,
    title: TourWords.recordTitle,
    detail: TourWords.recordDetail,
  ),
  TourStop(
    target: summary,
    pad: 6,
    glyph: Glyph.eye,
    title: TourWords.summaryTitle,
    detail: TourWords.summaryDetail,
  ),
  TourStop(
    target: more,
    round: true,
    pad: 8,
    glyph: Glyph.safe,
    title: TourWords.backupTitle,
    detail: TourWords.backupDetail,
  ),
];
