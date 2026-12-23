import 'package:flutter_test/flutter_test.dart';

import '../support/accessibility_checks.dart';
import '../support/built_places.dart';
import '../support/places.dart';
import '../support/word_checks.dart';

/// Every place a person reaches (places.dart), checked against Android's
/// accessibility guidelines: each tap target at least 48 dp and named for
/// a screen reader, and no words drawn in Flutter's warning style, the
/// yellow double underline of text with no Material above it
/// ([tapTargetFaults]); and words on their grounds at 4.5:1, on both
/// themes ([contrastFaults]); and no page that says too much
/// ([wordFaults]; what is built where it stands, a ledger that does not
/// open or keys being changed, may explain at length). How each page holds with large text is
/// layout_*_test.dart's.
///
/// Android's guidelines hold on the smallest phones too, where a row of
/// targets has the least room: 320 and 360 dp as well as 400. This file
/// holds 400 dp; 320 and 360 dp, and the contrast at 360 dp in light and
/// dark (review 55 #5), are checked in the 100% rounds of
/// layout_small_test.dart, layout_common_test.dart and
/// layout_common_dark_test.dart, on the place each opens for its layout,
/// so no look is opened twice (review 159 R159-3).
void main() {
  setUpAll(loadFonts);

  for (final place in allPlaces) {
    testWidgets(
      '400 dp, ${place.name}: tap targets are 48 dp and named, no text too long',
      (tester) async {
        final semantics = tester.ensureSemantics();
        await place.open(tester, const Look(400, 1, height: 2600));
        final faults = await tapTargetFaults(
          tester,
          width: 400,
          place: place.name,
        );
        faults.addAll(
          wordFaults(place.name, explains: builtPlaces.contains(place)),
        );
        semantics.dispose();
        expect(faults, isEmpty, reason: faults.join('\n'));
      },
    );
  }
}
