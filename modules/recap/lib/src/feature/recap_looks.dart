import 'package:design/display/amount.dart' show AmountSense;
import 'package:design/display/shown.dart';
import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:flutter/widgets.dart';

import '../model/recap_reads.dart';

/// What the app gives 月結回顧 to draw with: an icon by its name, and what
/// a failure says and where it is kept.
final class RecapLooks {
  const RecapLooks({
    required this.glyphOf,
    required this.problemNote,
    required this.record,
  });

  /// The glyph of an icon's name.
  final Glyph Function(String icon) glyphOf;

  /// What the person is told when a step failed, with the error.
  final String Function(String what, Object error) problemNote;

  /// Keeps the error of a step in the error log, with where it was
  /// thrown when known.
  final void Function(String what, Object error, [StackTrace? stack]) record;
}

/// What a card is drawn from: the book's [reads], the app's [looks], and
/// whether amounts are written as dots ([hidden]: 隱藏金額 in the app, or
/// only on these cards before one is kept as a picture).
final class RecapScope {
  const RecapScope(this.reads, this.looks, {required this.hidden});

  final RecapReads reads;
  final RecapLooks looks;
  final bool hidden;

  Shown get _shown => Shown(hidden);

  /// [value] as an amount is written.
  String money(int value) => _shown.money(value);

  /// [value] as a screen reader says it.
  String spoken(int value) => _shown.spoken(value, sense: AmountSense.plain);

  /// The colour of the category [name], light and dark, and its glyph.
  Color colorOf(String name) => shownColor(Color(reads.category(name).color));
  Glyph glyphOf(String name) => looks.glyphOf(reads.category(name).icon);
}
