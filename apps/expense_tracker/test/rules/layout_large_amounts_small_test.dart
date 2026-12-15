import '../support/layout_checks.dart';
import '../support/places.dart';

/// [largePlaces], the book whose figures run to eight and nine digits, on
/// a small phone (320 dp) with large text: 130%, 150% and Android's 200%.
/// The narrowest room for the widest figures, where a figure that would
/// shrink below six tenths of its size goes under its words instead
/// (review 132).
void main() => layoutTests(
  320.0,
  texts: const [1.3, 1.5],
  at: largePlaces,
  what: ', large amounts',
);
