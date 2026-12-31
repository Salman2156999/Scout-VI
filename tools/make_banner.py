"""Makes docs/preview/banner.png (1280 x 720) for listings, from Scout's own preview images. Not a capture of the game.
Usage: python tools/make_banner.py   (needs Pillow; docs/preview/pages.png and scripts/Scout/icon.png)"""
import pathlib
from PIL import Image
root = pathlib.Path(__file__).resolve().parent.parent
pages = Image.open(root / "docs/preview/pages.png").convert("RGB"); icon = Image.open(root / "scripts/Scout/icon.png").convert("RGBA")
banner = Image.new("RGB", (1280, 720), (24, 28, 32))
for i, x in enumerate((10, 497, 984)):                      # the first row: home, one location, categories
    page = pages.crop((x, 10, x + 465, 823)); page = page.resize((343, 600), Image.LANCZOS); banner.paste(page, (190 + i * 361, 60))
icon = icon.resize((130, 130), Image.LANCZOS); banner.paste(icon, (30, 295), icon)
banner.save(root / "docs/preview/banner.png", optimize=True); print("docs/preview/banner.png", banner.size)
