import 'package:core/money/typed_text.dart' show searchKey;
import 'package:design/design_system.dart';
import 'package:design/display/amount.dart' show currencyName;
import 'package:design/glyphs.dart';
import 'package:design/places/flag_mark.dart';
import 'package:design/search_box.dart';
import 'package:design/shape.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../model/places.dart';
import '../model/words.dart';

/// 選國家: the places 匯率 may show, by continent, each a tap to show or
/// not, told to [onChanged] as it is tapped; one at least stays.
Future<void> pickPlaces(
  BuildContext context, {
  required List<String> shown,
  required ValueChanged<List<String>> onChanged,
}) => showSheet<void>(
  context,
  height: 0.75,
  (_) => _PlacePicker(shown: shown, onChanged: onChanged),
);

class _PlacePicker extends StatefulWidget {
  const _PlacePicker({required this.shown, required this.onChanged});

  final List<String> shown;
  final ValueChanged<List<String>> onChanged;

  @override
  State<_PlacePicker> createState() => _PlacePickerState();
}

class _PlacePickerState extends State<_PlacePicker> {
  final _text = TextEditingController();
  late var _shown = widget.shown;
  var _searching = false;

  static const _groups = [
    (RateWords.asia, RatePlaces.asia),
    (RateWords.europe, RatePlaces.europe),
    (RateWords.far, RatePlaces.far),
  ];

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _tap(String code) {
    final next = _shown.contains(code)
        ? [
            for (final c in _shown)
              if (c != code) c,
          ]
        : [..._shown, code];
    if (next.isEmpty) return;
    setState(() => _shown = next);
    widget.onChanged(next);
  }

  /// What the words typed leave of the groups, by country, currency or
  /// code.
  List<(String, List<String>)> get _found {
    final key = _searching ? searchKey(_text.text) : '';
    return [
      for (final (group, codes) in _groups)
        if ([
              for (final code in codes)
                if ([
                  RateWords.country(code),
                  currencyName(code),
                  code,
                ].any((name) => searchKey(name).contains(key)))
                  code,
            ]
            case final found when found.isNotEmpty)
          (group, found),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final found = _found;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: Space.s5, right: Space.s2),
          child: _head(),
        ),
        Expanded(
          child: found.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(Space.s5),
                  child: Sentence(
                    RateWords.notFound(_text.text.trim()),
                    style: mutedSmall,
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(
                    Space.s5,
                    0,
                    Space.s5,
                    Space.s6,
                  ),
                  children: [
                    for (final (group, codes) in found) ...[
                      Padding(
                        padding: const EdgeInsets.only(
                          top: Space.s4,
                          bottom: Space.s2,
                        ),
                        child: Semantics(
                          header: true,
                          child: Text(
                            group,
                            style: mutedSmall.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      CardGrid(
                        columns: crowdedPage(context) ? 2 : 3,
                        gap: Space.s2,
                        [for (final code in codes) _place(code)],
                      ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  Widget _head() => Row(
    children: [
      Expanded(
        child: _searching
            ? TextField(
                controller: _text,
                autofocus: true,
                textInputAction: TextInputAction.search,
                decoration: searchBoxLook(
                  context,
                  hint: RateWords.hint,
                  onSheet: true,
                  onClear: () => setState(() {
                    _searching = false;
                    _text.clear();
                  }),
                ),
                onChanged: (_) => setState(() {}),
              )
            : Semantics(
                header: true,
                child: const OneLine(
                  RateWords.pick,
                  style: TextStyle(
                    fontSize: TextSize.heading,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
      ),
      if (!_searching)
        IconButton(
          tooltip: RateWords.search,
          onPressed: () => setState(() => _searching = true),
          icon: const GlyphIcon(Glyph.search, size: 20),
        ),
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text(RateWords.done),
      ),
    ],
  );

  Widget _place(String code) {
    final chosen = _shown.contains(code);
    final country = RateWords.country(code);
    return TapArea(
      onTap: () => _tap(code),
      selected: chosen,
      label: RateWords.spokenPlace(country, currencyName(code)),
      child: Container(
        constraints: const BoxConstraints(minHeight: Space.target),
        padding: const EdgeInsets.symmetric(horizontal: Space.s2),
        decoration: BoxDecoration(
          color: chosen ? solidFill(AppColors.accent) : PressColors.choice,
          borderRadius: BorderRadius.circular(Radii.large),
        ),
        child: Row(
          children: [
            FlagMark(code, size: IconTile.inline),
            const SizedBox(width: Space.s2),
            Expanded(
              child: OneLine(
                country,
                style: TextStyle(
                  fontSize: TextSize.body,
                  fontWeight: FontWeight.w700,
                  color: chosen ? solidInk(AppColors.accent) : AppColors.ink,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
