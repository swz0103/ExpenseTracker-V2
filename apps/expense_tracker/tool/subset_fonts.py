"""Subsets Noto Sans TC to what the app draws (PRF-09, SEC-10).

The full Noto Sans TC (Google Fonts' static Medium and ExtraBold, about
6 MB each: the app's body text is a step heavier than Regular, and its
bold a step heavier than Bold, so small text stays firm on a phone)
holds about 16,000 ideographs; the app keeps:

- every ideograph of Big5's first level (5,401 常用字, the characters of
  most text written in Taiwan) and Big5's symbols;
- the 1,000 ideographs of Big5's second level (次常用字) most used, by a
  documented count, and a few more of names and food
  (tool/subset_extra_chars.txt, which says where they come from): the
  characters of names of people and shops (瑋 鑫 翊 鈺 婕) and of food
  (粿 粄 焗 鱈) an account, a category or a note often holds (review 142
  MED-1);
- every character the app's own code holds (app, packages, modules,
  infrastructure), so no word of a screen is drawn in another font
  (test/rules/font_coverage_test.dart checks it);
- every glyph of the font that is not an ideograph (punctuation, kana,
  bopomofo, full-width forms, Latin): a few hundred.

An ideograph outside these (a rarer character of a name, a shop or a
note) is drawn by the phone's own Chinese font, its shape and weight
perhaps a little different (a phone's maker may have its own font; the
bold may be one the phone makes up). The app's text names Traditional
Chinese of Taiwan as its language (`appFont`), so the phone picks its
Traditional glyphs, never Simplified or Japanese ones. Run from
apps/expense_tracker with fontTools installed, on the full fonts (not on
the subsets this writes):

    python3 tool/subset_fonts.py FULL_MEDIUM.ttf FULL_EXTRABOLD.ttf

Writes fonts/NotoSansTC-Medium.ttf and fonts/NotoSansTC-ExtraBold.ttf,
each declared at its own weight in pubspec.yaml (500 and 800;
test/rules/font_weights_test.dart checks it).
"""

import pathlib
import sys

from fontTools import subset
from fontTools.ttLib import TTFont

ROOTS = ["lib", "../../packages", "../../modules", "../../infrastructure"]

# Tables of characters, not words drawn: the Big5 decoder of an import
# holds every character Big5 has.
TABLES = {"big5_table.dart"}


def is_ideograph(c):
    return (
        0x3400 <= c <= 0x4DBF
        or 0x4E00 <= c <= 0x9FFF
        or 0xF900 <= c <= 0xFAFF
        or c >= 0x20000
    )


def big5(first, last):
    """The characters Big5 encodes from lead byte [first] to [last]."""
    found = set()
    for hi in range(first, last + 1):
        for lo in list(range(0x40, 0x7F)) + list(range(0xA1, 0xFF)):
            try:
                found.add(ord(bytes([hi, lo]).decode("big5")))
            except UnicodeDecodeError:
                pass
    return found


def used():
    """Every character the app's code holds."""
    found = set()
    for root in ROOTS:
        for path in pathlib.Path(root).rglob("*.dart"):
            if "/lib/" not in path.as_posix() and root != "lib":
                continue
            if path.name in TABLES:
                continue
            found.update(ord(c) for c in path.read_text(encoding="utf-8"))
    return found


def common():
    """The characters of tool/subset_extra_chars.txt."""
    path = pathlib.Path(__file__).with_name("subset_extra_chars.txt")
    lines = path.read_text(encoding="utf-8").splitlines()
    return {ord(c) for line in lines if not line.startswith("#") for c in line}


def kept(font_path):
    cmap = TTFont(font_path).getBestCmap()
    wanted = big5(0xA1, 0xC6) | used() | common()
    return sorted(c for c in cmap if not is_ideograph(c) or c in wanted)


def main(medium, extra_bold):
    # One set for both weights, so a character has both or neither.
    codes = sorted(set(kept(medium)) & set(kept(extra_bold)))
    options = subset.Options()
    options.layout_features = ["*"]
    options.name_IDs = ["*"]
    options.name_languages = ["*"]
    options.notdef_outline = True
    options.recalc_bounds = True
    for source, out in [
        (medium, "fonts/NotoSansTC-Medium.ttf"),
        (extra_bold, "fonts/NotoSansTC-ExtraBold.ttf"),
    ]:
        font = subset.load_font(source, options)
        subsetter = subset.Subsetter(options)
        subsetter.populate(unicodes=codes)
        subsetter.subset(font)
        subset.save_font(font, out, options)
        ideographs = sum(1 for c in codes if is_ideograph(c))
        print(f"{out}: {len(codes)} characters, {ideographs} ideographs")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2])
