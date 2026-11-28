"""Draws Banto's toolbar/store icons (an indigo tile with a shop awning).

Run: python3 tool/make_icons.py  → web/icons/icon-{16,32,48,128}.png
"""
from pathlib import Path
from PIL import Image, ImageDraw

INDIGO = (31, 58, 95, 255)
WASHI = (251, 248, 243, 255)
VERMILION = (200, 85, 61, 255)
OUT = Path(__file__).resolve().parent.parent / "web" / "icons"


def draw(size: int) -> Image.Image:
    s = 8  # supersample
    n = size * s
    img = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([0, 0, n - 1, n - 1], radius=int(n * 0.22), fill=INDIGO)
    u = n / 24
    # Awning: alternating stripes under a trapezoid outline.
    top, bottom = 5.5 * u, 10 * u
    left, right = 4 * u, 20 * u
    stripes = 4
    w = (right - left) / stripes
    for i in range(stripes):
        x0 = left + i * w
        color = VERMILION if i % 2 == 0 else WASHI
        d.polygon(
            [(x0 + 0.4 * u, top), (x0 + w + 0.4 * u, top), (x0 + w, bottom), (x0, bottom)],
            fill=color,
        )
        d.pieslice([x0, bottom - w / 2, x0 + w, bottom + w / 2], 0, 180, fill=color)
    # Shop body + door.
    d.rectangle([5.5 * u, bottom + w / 2, 18.5 * u, 19.5 * u], fill=WASHI)
    d.rectangle([10.3 * u, 14 * u, 13.7 * u, 19.5 * u], fill=INDIGO)
    return img.resize((size, size), Image.LANCZOS)


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    for size in (16, 32, 48, 128):
        draw(size).save(OUT / f"icon-{size}.png")
    print("wrote", OUT)
