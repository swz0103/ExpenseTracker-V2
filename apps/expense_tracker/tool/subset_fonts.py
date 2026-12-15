"""Subsets Noto Sans TC to what the app draws (PRF-09, SEC-10).

The full Noto Sans TC (Google Fonts' static Regular and Bold, about 6 MB
each) holds about 16,000 ideographs; the app keeps:

- every ideograph of Big5's first level (5,401 常用字, the characters of
  most text written in Taiwan) and Big5's symbols;
- every character the app's own code holds (app, packages, modules,
  infrastructure), so no word of a screen is drawn in another font
  (test/rules/font_coverage_test.dart checks it);
- every glyph of the font that is not an ideograph (punctuation, kana,
  bopomofo, full-width forms, Latin): a few hundred.

An ideograph outside these (a rare character typed in a note) is drawn by
the phone's own CJK font: on Android that is Noto Sans CJK, the same
design. Run from apps/expense_tracker with fontTools installed, on the
full fonts (not on the subsets this writes):

    python3 tool/subset_fonts.py FULL_REGULAR.ttf FULL_BOLD.ttf

Writes fonts/NotoSansTC-Regular.ttf and fonts/NotoSansTC-Bold.ttf.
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


def kept(font_path):
    cmap = TTFont(font_path).getBestCmap()
    wanted = big5(0xA1, 0xC6) | used()
    return sorted(c for c in cmap if not is_ideograph(c) or c in wanted)


def main(regular, bold):
    # One set for both weights, so a character has both or neither.
    codes = sorted(set(kept(regular)) & set(kept(bold)))
    options = subset.Options()
    options.layout_features = ["*"]
    options.name_IDs = ["*"]
    options.name_languages = ["*"]
    options.notdef_outline = True
    options.recalc_bounds = True
    for source, out in [
        (regular, "fonts/NotoSansTC-Regular.ttf"),
        (bold, "fonts/NotoSansTC-Bold.ttf"),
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
