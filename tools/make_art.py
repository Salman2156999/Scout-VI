"""Draws Scout's original artwork: the home-screen icon and the white in-app glyph sheet (two rows of 16).
Usage: python tools/make_art.py   (needs Pillow; the finished PNGs are kept in scripts/Scout)"""
import math, pathlib
from PIL import Image, ImageDraw
OUT = pathlib.Path(__file__).resolve().parent.parent / "scripts" / "Scout"
SS = 8  # drawn this many times larger, then reduced, for smooth edges
TEAL, INK = (45, 196, 182, 255), (24, 28, 32, 255)

def pin(d, cx, cy, r, tip, fill):
    """A map pin: a circle whose tangents meet at a point `tip` below its centre."""
    a = math.acos(r / tip)
    left = (cx - r * math.sin(a), cy + r * math.cos(a)); right = (cx + r * math.sin(a), cy + r * math.cos(a))
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=fill)
    d.polygon([left, right, (cx, cy + tip)], fill=fill)

def disc(d, cx, cy, r, fill): d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=fill)

def icon():
    n = 256 * SS; im = Image.new("RGBA", (n, n), (0, 0, 0, 0)); d = ImageDraw.Draw(im); s = SS
    disc(d, 128 * s, 128 * s, 126 * s, INK)
    pin(d, 128 * s, 108 * s, 58 * s, 104 * s, TEAL)
    disc(d, 128 * s, 108 * s, 37 * s, INK)              # the lens
    disc(d, 128 * s, 108 * s, 26 * s, TEAL)
    disc(d, 128 * s, 108 * s, 15 * s, INK)
    disc(d, 137 * s, 99 * s, 5 * s, (235, 245, 244, 255))  # its glint
    im.resize((256, 256), Image.LANCZOS).save(OUT / "icon.png")

def star_points(cx, cy, r):
    return [(cx + (r if i % 2 == 0 else r * 0.45) * math.sin(i * math.pi / 5),
             cy - (r if i % 2 == 0 else r * 0.45) * math.cos(i * math.pi / 5)) for i in range(10)]

def glyphs():
    cell = 64 * SS; W = (255, 255, 255, 255); C = (0, 0, 0, 0)
    sheet = Image.new("RGBA", (1024, 128), (255, 255, 255, 0))
    def draw(i, fn):
        im = Image.new("RGBA", (cell, cell), C); fn(ImageDraw.Draw(im), SS)
        alpha = im.getchannel("A").resize((64, 64), Image.LANCZOS)
        out = Image.new("RGBA", (64, 64), (255, 255, 255, 0)); out.putalpha(alpha); sheet.paste(out, (i % 16 * 64, i // 16 * 64))
    def g_pin(d, s): pin(d, 32*s, 25*s, 17*s, 32*s, W); disc(d, 32*s, 25*s, 7*s, C)
    def g_add(d, s):
        g_pin(d, s); disc(d, 32*s, 25*s, 17*s, W)
        d.rectangle([30*s, 16*s, 34*s, 34*s], fill=C); d.rectangle([23*s, 23*s, 41*s, 27*s], fill=C)
    def g_list(d, s):
        for y in (17, 32, 47):
            disc(d, 13*s, y*s, 4*s, W); d.rounded_rectangle([23*s, (y-3)*s, 55*s, (y+3)*s], 3*s, fill=W)
    def g_star(d, s): d.polygon([(x*s, y*s) for x, y in star_points(32, 34, 25)], fill=W)
    def g_star_line(d, s):
        g_star(d, s); d.polygon([(x*s, y*s) for x, y in star_points(32, 34, 16.5)], fill=C)
    def g_chevron(d, s): d.line([(25*s, 16*s), (41*s, 32*s), (25*s, 48*s)], fill=W, width=6*s, joint="curve")
    def g_nav(d, s): d.polygon([(53*s, 11*s), (35*s, 54*s), (29*s, 35*s), (10*s, 29*s)], fill=W)
    def g_check(d, s): d.line([(14*s, 33*s), (27*s, 46*s), (51*s, 19*s)], fill=W, width=7*s, joint="curve")
    def g_cross(d, s):
        d.line([(13*s, 13*s), (51*s, 51*s)], fill=W, width=9*s); d.line([(51*s, 13*s), (13*s, 51*s)], fill=W, width=9*s)
    def g_circle(d, s): disc(d, 32*s, 32*s, 27*s, W); disc(d, 32*s, 32*s, 18*s, C)
    def poly(d, s, pts, f=W): d.polygon([(x*s, y*s) for x, y in pts], fill=f)
    def box(d, s, x0, y0, x1, y1, r=0, f=W): d.rounded_rectangle([x0*s, y0*s, x1*s, y1*s], r*s, fill=f)
    def g_house(d, s): poly(d, s, [(32, 9), (57, 32), (7, 32)]); box(d, s, 14, 29, 50, 54, 3); box(d, s, 27, 38, 37, 55, 0, C)
    def g_bag(d, s):
        d.arc([22*s, 8*s, 42*s, 32*s], 180, 360, fill=W, width=5*s); box(d, s, 11, 21, 53, 55, 6)
        d.arc([22*s, 20*s, 42*s, 40*s], 0, 180, fill=C, width=4*s)
    def g_car(d, s):
        poly(d, s, [(19, 15), (45, 15), (52, 31), (12, 31)]); box(d, s, 7, 28, 57, 47, 6); box(d, s, 11, 42, 20, 54, 3); box(d, s, 44, 42, 53, 54, 3)
        poly(d, s, [(22, 20), (42, 20), (46, 29), (18, 29)], C); disc(d, 16*s, 37*s, 3.5*s, C); disc(d, 48*s, 37*s, 3.5*s, C)
    def g_hide(d, s):
        d.ellipse([6*s, 17*s, 58*s, 47*s], fill=W); disc(d, 32*s, 32*s, 10*s, C); disc(d, 32*s, 32*s, 5*s, W)
        d.line([(13*s, 55*s), (55*s, 13*s)], fill=C, width=11*s); d.line([(11*s, 53*s), (53*s, 11*s)], fill=W, width=5*s)
    def g_scenic(d, s): poly(d, s, [(5, 53), (25, 20), (37, 40), (43, 31), (59, 53)]); disc(d, 46*s, 17*s, 7*s, W)
    def g_flag(d, s): box(d, s, 13, 9, 18, 57, 2); poly(d, s, [(18, 12), (53, 12), (44, 24), (53, 37), (18, 37)])
    def g_tag(d, s): poly(d, s, [(9, 9), (33, 9), (56, 32), (32, 56), (9, 33)]); disc(d, 20*s, 20*s, 5*s, C)
    def g_pencil(d, s): poly(d, s, [(41, 10), (54, 23), (24, 53), (9, 55), (11, 40)]); d.line([(36*s, 15*s), (49*s, 28*s)], fill=C, width=3*s)
    def g_trash(d, s):
        box(d, s, 11, 14, 53, 20, 2); box(d, s, 25, 8, 39, 16, 2); poly(d, s, [(15, 24), (49, 24), (46, 57), (18, 57)])
        for x in (25, 32, 39): box(d, s, x-1.5, 30, x+1.5, 51, 1, C)
    def g_sort(d, s):
        poly(d, s, [(20, 9), (32, 24), (8, 24)]); box(d, s, 17, 22, 23, 54); poly(d, s, [(44, 55), (56, 40), (32, 40)]); box(d, s, 41, 10, 47, 42)
    def g_spot(d, s): disc(d, 32*s, 32*s, 23*s, W); disc(d, 32*s, 32*s, 16*s, C); disc(d, 32*s, 32*s, 8*s, W)
    def g_erase(d, s):
        poly(d, s, [(22, 14), (57, 14), (57, 50), (22, 50), (6, 32)]); d.line([(30*s, 24*s), (46*s, 40*s)], fill=C, width=5*s); d.line([(46*s, 24*s), (30*s, 40*s)], fill=C, width=5*s)
    def g_shift(d, s): poly(d, s, [(32, 9), (56, 34), (42, 34), (42, 54), (22, 54), (22, 34), (8, 34)])
    def g_square(d, s): box(d, s, 8, 8, 56, 56, 2); box(d, s, 17, 17, 47, 47, 0, C)
    for i, fn in enumerate((g_pin, g_add, g_list, g_star, g_star_line, g_chevron, g_nav, g_check, g_cross, g_circle, g_house, g_bag, g_car, g_hide, g_scenic, g_flag, g_tag, g_pencil, g_trash, g_sort, g_spot, g_erase, g_shift, g_square)): draw(i, fn)
    sheet.save(OUT / "glyphs.png")

icon(); glyphs(); print("wrote", OUT / "icon.png", "and glyphs.png")
