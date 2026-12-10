#!/usr/bin/env python3
"""Patches the bundled pixel fonts (see assets/fonts/README.md).

Usage: patch_pixel_fonts.py DIR   (DIR holds the static TTFs)

1. U+2192 (arrow): neither Pixelify Sans nor VT323 has it. A composite glyph
   "arrowright" is built from the font's own hyphen (shaft) and greater
   (head) glyphs, offsets on the font's pixel grid, mapped in the cmap.
2. Pixelify Sans "five": the original 5 has a rounded top-left corner and
   reads as "S". It is redrawn as a squared 5 (top bar, left stem, middle bar,
   right stem, bottom bar) from the weight's own "E" metrics.

Needs fontTools. Safe to run twice.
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
        return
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


def square_five(font):
    glyf = font['glyf']
    five, e = glyf['five'], glyf['E']
    if len(five.coordinates) != 32:  # already patched
        return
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


def check(font):
    assert 0x2192 in font.getBestCmap()
    assert 'fvar' not in font


def main(directory):
    for path in sorted(Path(directory).glob('*.ttf')):
        font = TTFont(path)
        if path.name.startswith('Pixelify'):
            add_arrow(font, 'pix')
            square_five(font)
        elif path.name.startswith('VT323'):
            add_arrow(font, 'vt')
        else:
            continue
        check(font)
        font.save(path)
        print('patched', path.name)


if __name__ == '__main__':
    main(sys.argv[1])
