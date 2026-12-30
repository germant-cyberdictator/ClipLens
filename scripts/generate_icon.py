#!/usr/bin/env python3
"""Draws the app icon and writes ClipLens/ClipLens.icns.

    python3 scripts/generate_icon.py

Needs only Python itself. The result is part of the repository, so this has to
run again only after changing the drawing. Shapes are described on a canvas of
1024 by 1024 units with the origin in the top left corner.
"""

import math
import struct
import zlib
from pathlib import Path

OUTPUT = Path(__file__).resolve().parent.parent / "ClipLens" / "ClipLens.icns"

# Entry in the icon file and its size in pixels.
ENTRIES = [
    (b"icp4", 16), (b"icp5", 32), (b"ic07", 128), (b"ic08", 256), (b"ic09", 512),
    (b"ic11", 32), (b"ic12", 64), (b"ic13", 256), (b"ic14", 512), (b"ic10", 1024),
]

TILE_TOP, TILE_BOTTOM = (92, 155, 255), (28, 62, 172)
GLASS_TOP, GLASS_BOTTOM = (46, 98, 214), (22, 50, 146)
WHITE, HIGHLIGHT = (255, 255, 255), (255, 210, 84)

# Lines of text: top edge and right end. All start at the same left edge.
LINES = [(270, 740), (382, 640), (494, 676), (606, 604)]
LINE_LEFT, LINE_HEIGHT = 226, 46
LENS_X, LENS_Y, LENS_RADIUS, LENS_RING, ZOOM = 600, 573, 232, 44, 1.5


# Signed distances: negative inside a shape, positive outside.

def rounded_box(x, y, left, top, right, bottom, radius):
    dx = abs(x - (left + right) / 2) - (right - left) / 2 + radius
    dy = abs(y - (top + bottom) / 2) - (bottom - top) / 2 + radius
    return math.hypot(max(dx, 0), max(dy, 0)) + min(max(dx, dy), 0) - radius


def segment(x, y, x1, y1, x2, y2, width):
    dx, dy = x2 - x1, y2 - y1
    along = max(0, min(1, ((x - x1) * dx + (y - y1) * dy) / (dx * dx + dy * dy)))
    return math.hypot(x - x1 - along * dx, y - y1 - along * dy) - width / 2


def text(x, y):
    return min(rounded_box(x, y, LINE_LEFT, top, right, top + LINE_HEIGHT, LINE_HEIGHT / 2) for top, right in LINES)


def blend(top, bottom, y):
    share = max(0, min(1, (y - 100) / 824))
    return tuple(a + (b - a) * share for a, b in zip(top, bottom))


def color(x, y, unit):
    """The color at one point. `unit` is the width of a pixel."""
    red = green = blue = alpha = 0.0

    def paint(rgb, opacity):
        nonlocal red, green, blue, alpha
        if opacity <= 0:
            return
        total = opacity + alpha * (1 - opacity)
        red, green, blue = (
            (new * opacity + old * alpha * (1 - opacity)) / total for new, old in zip(rgb, (red, green, blue)))
        alpha = total

    def inside(distance):
        return max(0.0, min(1.0, 0.5 - distance / unit))

    def shadow(distance, blur, strength):
        return strength * max(0.0, min(1.0, 0.5 - distance / (2 * blur))) ** 2

    paint((0, 0, 0), shadow(rounded_box(x, y - 14, 100, 100, 924, 924, 186), 34, 0.5))
    tile = inside(rounded_box(x, y, 100, 100, 924, 924, 186))
    if tile == 0:
        return red, green, blue, alpha

    paint(blend(TILE_TOP, TILE_BOTTOM, y), tile)
    paint(WHITE, tile * 0.62 * inside(text(x, y)))

    lens = math.hypot(x - LENS_X, y - LENS_Y) - LENS_RADIUS
    end = LENS_RADIUS / math.sqrt(2)
    handle = segment(x, y, LENS_X + end, LENS_Y + end, LENS_X + end + 70, LENS_Y + end + 70, 78)
    paint((8, 20, 70), tile * shadow(min(lens, handle) - 6, 30, 0.8))
    paint(WHITE, tile * inside(min(lens, handle)))
    # Behind the glass the same text appears larger.
    glass = inside(lens + LENS_RING)
    paint(blend(GLASS_TOP, GLASS_BOTTOM, y), glass)
    larger = ZOOM * text(LENS_X + (x - LENS_X) / ZOOM, LENS_Y + (y - LENS_Y) / ZOOM)
    paint(HIGHLIGHT, glass * inside(larger))
    return red, green, blue, alpha


def png(size):
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

    unit = 1024 / size
    rows = bytearray()
    for row in range(size):
        rows.append(0)
        for column in range(size):
            red, green, blue, alpha = color((column + 0.5) * unit, (row + 0.5) * unit, unit)
            rows += bytes(round(value) for value in (red, green, blue, alpha * 255))
    header = struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0)
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(bytes(rows), 9))
            + chunk(b"IEND", b""))


def main():
    pictures = {size: png(size) for size in sorted({size for _, size in ENTRIES})}
    entries = b"".join(kind + struct.pack(">I", len(pictures[size]) + 8) + pictures[size] for kind, size in ENTRIES)
    OUTPUT.write_bytes(b"icns" + struct.pack(">I", len(entries) + 8) + entries)
    print(f"Wrote {OUTPUT}")


if __name__ == "__main__":
    main()
