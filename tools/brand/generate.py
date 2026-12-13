"""Generate StockMesh brand images from the Stitch logo mark.

The Stitch exports use Material Symbols `inventory_2` (filled) in primary
green #006B2C, on a white rounded tile, as the StockMesh logo. This renders
that exact glyph from Flutter's bundled MaterialIcons font into the source
images used by flutter_launcher_icons and flutter_native_splash.

    python tools/brand/generate.py <path to materialicons-regular.otf>

When a final logo exists, replace these PNGs in assets/brand/ (same names
and sizes; the Windows .ico is written by this script) and re-run:
                        dart run flutter_launcher_icons
                        dart run flutter_native_splash:create
"""

import os
import sys

from PIL import Image, ImageDraw, ImageFont

GREEN = (0x00, 0x6B, 0x2C, 255)
WHITE = (255, 255, 255, 255)
OUTLINE = (0xBD, 0xCA, 0xBA, 255)
GLYPH = ""  # Icons.inventory_2_rounded (same mark the app shows)
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "brand")


def mark(font_path, size, mark_frac, color, bg=None, radius_frac=0.0, border=None):
    """Square image with the glyph's ink centred and scaled to mark_frac."""
    s = 4  # supersample for smooth edges
    big = size * s
    img = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    if bg is not None:
        r = int(big * radius_frac)
        d.rounded_rectangle([0, 0, big - 1, big - 1], radius=r, fill=bg)
        if border is not None:
            w = max(1, big // 128)
            d.rounded_rectangle([w, w, big - 1 - w, big - 1 - w], radius=r, outline=border, width=w)
    target = big * mark_frac
    font = ImageFont.truetype(font_path, int(target * 1.25))
    l, t, rgt, b = font.getbbox(GLYPH)
    scale = target / max(rgt - l, b - t)
    font = ImageFont.truetype(font_path, int(target * 1.25 * scale))
    l, t, rgt, b = font.getbbox(GLYPH)
    x = (big - (rgt - l)) / 2 - l
    y = (big - (b - t)) / 2 - t
    d.text((x, y), GLYPH, font=font, fill=color)
    return img.resize((size, size), Image.LANCZOS)


def main():
    font_path = sys.argv[1]
    os.makedirs(OUT, exist_ok=True)
    save = lambda img, name: img.save(os.path.join(OUT, name))

    # Full app icon (legacy Android, Windows .ico, Play Store): white mark
    # on a green rounded square.
    save(mark(font_path, 1024, 0.56, WHITE, bg=GREEN, radius_frac=0.22), "app_icon.png")
    save(mark(font_path, 512, 0.56, WHITE, bg=GREEN, radius_frac=0.22), "play_store_icon.png")
    # Android adaptive icon foreground: mark inside the 66/108 safe zone.
    save(mark(font_path, 1024, 0.40, WHITE), "icon_foreground.png")
    # Android 13 themed (monochrome) icon: same shape, system tints it.
    save(mark(font_path, 1024, 0.40, WHITE), "icon_monochrome.png")
    # Splash (Android 12+ masks to a 2/3 circle; keep mark well inside).
    save(mark(font_path, 960, 0.38, GREEN), "splash_android12.png")
    # Splash for older Android: the Stitch logo tile (white, outline, mark).
    save(mark(font_path, 288, 0.58, GREEN, bg=WHITE, radius_frac=0.25, border=OUTLINE), "splash_logo.png")
    # Plain mark for documents / web.
    save(mark(font_path, 1024, 0.9, GREEN), "logo_mark.png")
    # Windows icon (taskbar, title bar, Start menu, installer): multi-size.
    ico = os.path.join(os.path.dirname(__file__), "..", "..", "windows", "runner", "resources", "app_icon.ico")
    mark(font_path, 1024, 0.56, WHITE, bg=GREEN, radius_frac=0.22).save(
        ico, sizes=[(n, n) for n in (16, 24, 32, 48, 64, 128, 256)])
    print("written to", os.path.abspath(OUT), "and", os.path.abspath(ico))


if __name__ == "__main__":
    main()
