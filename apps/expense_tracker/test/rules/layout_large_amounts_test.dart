import '../support/layout_checks.dart';
import '../support/places.dart';

/// Every place of the app on a book whose figures run to eight and nine
/// digits, with a long category name ([largePlaces]), on a common phone
/// (360 dp) with the text at 100% and at Android's 200%: the demo book's
/// figures are too small to show a row with no room for a wide amount
/// (R111-4).
void main() => layoutTests(
  360.0,
  texts: const [1.0],
  at: largePlaces,
  what: ', large amounts',
  waived: const [
    // Cards two to a row hold a figure of 7 to 9 digits at 200% only
    // below six tenths of its size; one card to a row, or the figure
    // under the icon, changes how the page looks: left for a decision
    // (WP-o report).
    Waiver('信用卡', 'shrunk too small to read', 2.0, '本期應繳 cards'),
    Waiver('預算管理', 'shrunk too small to read', 2.0, 'pace cards, squares'),
    Waiver(
      'review: 預算 預估',
      'shrunk too small to read',
      2.0,
      'pace cards, squares',
    ),
  ],
);
