"""Draws Scout's original artwork: the home-screen icon and the white in-app glyph sheet.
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
    sheet = Image.new("RGBA", (1024, 64), (255, 255, 255, 0))
    def draw(i, fn):
        im = Image.new("RGBA", (cell, cell), C); fn(ImageDraw.Draw(im), SS)
        alpha = im.getchannel("A").resize((64, 64), Image.LANCZOS)
        out = Image.new("RGBA", (64, 64), (255, 255, 255, 0)); out.putalpha(alpha); sheet.paste(out, (i * 64, 0))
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
    for i, fn in enumerate((g_pin, g_add, g_list, g_star, g_star_line, g_chevron, g_nav, g_check, g_cross, g_circle)): draw(i, fn)
    sheet.save(OUT / "glyphs.png")

icon(); glyphs(); print("wrote", OUT / "icon.png", "and glyphs.png")
