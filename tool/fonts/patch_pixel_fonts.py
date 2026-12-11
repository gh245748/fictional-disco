#!/usr/bin/env python3
"""Patches the bundled pixel fonts (see assets/fonts/README.md).

Usage: patch_pixel_fonts.py DIR   (DIR holds the static TTFs)

1. U+2192 (arrow): neither Pixelify Sans nor VT323 has it. A composite glyph
   "arrowright" is built from the font's own hyphen (shaft) and greater
   (head) glyphs, offsets on the font's pixel grid, mapped in the cmap.
2. Pixelify Sans "five": the original 5 has a rounded top-left corner and
   reads as "S". It is redrawn as a squared 5 (top bar, left stem, middle bar,
   right stem, bottom bar) from the weight's own "E" metrics.
3. Pixelify Sans "B": the original B has notched left corners and a middle
   bar that stops short of the stem, so at phone sizes it reads as "8". It
   is redrawn with one straight left stem, square left corners and a middle
   bar joined to the stem (two closed counters); the right side, with its
   notched corners and waist, is kept from the weight's own "B".

Needs fontTools. Safe to run twice: a font already patched is left as is.
"""
import sys
from pathlib import Path

from fontTools.ttLib import TTFont
from fontTools.ttLib.tables._g_l_y_f import (
    ARGS_ARE_XY_VALUES,
    Glyph,
    GlyphComponent,
)

ARROW = {
    # (hyphen offsets, '>' offset, advance)
    'pix': ([(45, 56), (300, 56), (560, 56)], (360, 0), 960),
    'vt': ([(0, 0), (160, 0), (240, 0)], (240, 0), 600),
}


def add_arrow(font, kind):
    if 0x2192 in font.getBestCmap():
        return False
    hyphens, head, adv = ARROW[kind]
    cmap = font.getBestCmap()
    comps = []
    for name, (dx, dy) in [(cmap[ord('-')], h) for h in hyphens] + [
        (cmap[ord('>')], head)
    ]:
        c = GlyphComponent()
        c.glyphName, c.x, c.y, c.flags = name, dx, dy, ARGS_ARE_XY_VALUES
        comps.append(c)
    g = Glyph()
    g.numberOfContours = -1
    g.components = comps
    name = 'arrowright'
    order = font.getGlyphOrder() + [name]
    font.setGlyphOrder(order)
    font['glyf'].glyphs[name] = g
    font['glyf'].glyphOrder = order
    g.recalcBounds(font['glyf'])
    font['hmtx'][name] = (adv, g.xMin)
    for t in font['cmap'].tables:
        if t.format in (4, 12):
            t.cmap[0x2192] = name
    font['maxp'].numGlyphs = len(order)
    return True


def square_five(font):
    glyf = font['glyf']
    five, e = glyf['five'], glyf['E']
    if len(five.coordinates) != 32:  # already patched
        return False
    o, k = list(five.coordinates), list(e.coordinates)
    left, right, top, bottom = k[2][0], k[8][0], k[5][1], k[0][1]
    bar_y, stem_x = k[12][1], k[12][0]  # top bar underside, stem inner edge
    mid_hi, mid_lo = k[13][1], k[16][1]  # middle bar
    base_y, inner_x = k[17][1], k[18][0]  # bottom bar top, right stem inner x
    notch_l, notch_r, notch_y = k[0][0], k[23][0], k[1][1]
    hook_y, hook_x = o[3][1], o[4][0]  # terminal hook of the bottom bar
    pts = [
        (left, top), (right, top), (right, bar_y), (stem_x, bar_y),
        (stem_x, mid_hi), (right, mid_hi), (right, notch_y),
        (notch_r, notch_y), (notch_r, bottom), (notch_l, bottom),
        (notch_l, notch_y), (left, notch_y), (left, hook_y),
        (hook_x, hook_y), (hook_x, base_y), (inner_x, base_y),
        (inner_x, mid_lo), (left, mid_lo),
    ]  # clockwise: an outer contour
    from fontTools.ttLib.tables._g_l_y_f import GlyphCoordinates

    five.coordinates = GlyphCoordinates(pts)
    five.endPtsOfContours = [len(pts) - 1]
    five.flags = bytearray([1] * len(pts))
    five.program.fromBytecode(b'')
    five.recalcBounds(glyf)
    return True


def square_b(font):
    glyf = font['glyf']
    b = glyf['B']
    if b.numberOfContours != 2:  # already patched (outer + two counters)
        return False
    o = list(b.coordinates)
    left, bottom, top = o[2][0], o[0][1], o[5][1]
    # Outer: the straight stem, then the original right side (o[6]..o[15]).
    outer = [(left, bottom), (left, top)] + o[6:16]
    # The original counter (o[16]..o[23]) split at the middle bar.
    (c0x, c0y), (c1x, _), (_, c2y), _, _, (_, c5y), (c6x, c6y), _ = o[16:24]
    lower = [(c0x, c0y), (c1x, c0y), (c1x, c2y), (c0x, c2y)]
    upper = [(c0x, c5y), (c6x, c5y), (c6x, c6y), (c0x, c6y)]
    pts = outer + lower + upper  # outer clockwise, counters anticlockwise
    from fontTools.ttLib.tables._g_l_y_f import GlyphCoordinates

    b.coordinates = GlyphCoordinates(pts)
    b.endPtsOfContours = [
        len(outer) - 1,
        len(outer) + len(lower) - 1,
        len(pts) - 1,
    ]
    b.numberOfContours = 3
    b.flags = bytearray([1] * len(pts))
    b.program.fromBytecode(b'')
    b.recalcBounds(glyf)
    return True


def check(font):
    assert 0x2192 in font.getBestCmap()
    assert 'fvar' not in font


def main(directory):
    for path in sorted(Path(directory).glob('*.ttf')):
        font = TTFont(path)
        if path.name.startswith('Pixelify'):
            changed = [add_arrow(font, 'pix'), square_five(font), square_b(font)]
        elif path.name.startswith('VT323'):
            changed = [add_arrow(font, 'vt')]
        else:
            continue
        check(font)
        if any(changed):  # an unchanged font is not re-saved (same bytes)
            font.save(path)
            print('patched', path.name)
        else:
            print('already patched', path.name)


if __name__ == '__main__':
    main(sys.argv[1])
