import 'package:design/places/flag_mark.dart';
import 'package:design/places/scene_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_rates/ledger_rates.dart';

void main() {
  test('every place has a flag and a picture, and is in one group', () {
    expect(RatePlaces.all.toSet(), FlagMark.codes.toSet());
    expect(RatePlaces.all.toSet(), SceneView.codes.toSet());
    expect(RatePlaces.all.toSet(), hasLength(RatePlaces.all.length));
  });

  test('those shown at first are places there are', () {
    expect(RatePlaces.all, containsAll(RatePlaces.first));
    expect(RatePlaces.first.toSet(), hasLength(RatePlaces.first.length));
  });
}
