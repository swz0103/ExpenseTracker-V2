import '../support/layout_checks.dart';
import '../support/places.dart';

/// Every place of the app on a book whose figures run to eight and nine
/// digits, with a long category name ([largePlaces]), on a common phone
/// (360 dp) with the text at 100% and at Android's 200%: the demo book's
/// figures are too small to show a row with no room for a wide amount
/// (R111-4). Cards whose figures do not fit side by side go one to a
/// row, and the mosaic folds more categories into 其他 (D160).
void main() => layoutTests(
  360.0,
  texts: const [1.0],
  at: largePlaces,
  what: ', large amounts',
);
