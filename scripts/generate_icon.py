#!/usr/bin/env python3
"""Generate the ClipLens app icon.

Draws an original "lens over text lines" mark with Pillow and emits
an .icns-compatible PNG set. Run on the Mac:

    python3 scripts/generate_icon.py
    iconutil -c icns ClipLens.iconset -o ClipLens/ClipLens.icns

Falls back to a pure-stdlib PNG writer if Pillow is unavailable so
the icon can always be regenerated.
"""

from __future__ import annotations

import struct
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ICONSET = ROOT / "ClipLens.iconset"
ICONSET.mkdir(exist_ok=True)

# Icon sizes required by iconutil for macOS.
SIZES = [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)]


def _write_png(path: Path, pixels: bytes, width: int, height: int) -> None:
    """Minimal RGBA PNG writer (no dependencies)."""
    def chunk(tag: bytes, data: bytes) -> bytes:
        crc = zlib.crc32(tag + data) & 0xFFFFFFFF
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)

    raw = b"".join(b"\x00" + pixels[y * width * 4:(y + 1) * width * 4] for y in range(height))
    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, level=9))
    png += chunk(b"IEND", b"")
    path.write_bytes(png)


def _draw(size: int) -> bytes:
    """Render the lens-over-text mark into an RGBA pixel buffer."""
    px = bytearray(size * size * 4)

    def set_px(x: int, y: int, r: int, g: int, b: int, a: int = 255) -> None:
        if 0 <= x < size and 0 <= y < size:
            i = (y * size + x) * 4
            px[i:i + 4] = bytes((r, g, b, a))

    # Rounded-square background: deep blue gradient.
    margin = size // 20
    radius = size // 6
    for y in range(size):
        for x in range(size):
            if x < margin or x >= size - margin or y < margin or y >= size - margin:
                continue
            # Corner rounding.
            cx = min(max(x, margin + radius), size - margin - radius - 1)
            cy = min(max(y, margin + radius), size - margin - radius - 1)
            if (x - cx) ** 2 + (y - cy) ** 2 > radius * radius:
                continue
            t = y / max(1, size - 1)
            r = int(30 + 30 * t)
            g = int(90 + 40 * t)
            b = int(190 + 40 * t)
            set_px(x, y, r, g, b)

    # Text lines (white, rounded).
    line_color = (255, 255, 255)
    line_h = max(2, size // 22)
    line_gap = size // 9
    top = size // 4
    for i, frac in enumerate((0.62, 0.45, 0.52)):
        y0 = top + i * (line_h + line_gap)
        x0 = size // 4
        x1 = int(size * frac)
        for y in range(y0, min(y0 + line_h, size)):
            for x in range(x0, min(x1, size)):
                set_px(x, y, *line_color)

    # Lens ring centered slightly right of the text block.
    cx, cy = int(size * 0.62), int(size * 0.5)
    ring_r = int(size * 0.30)
    ring_t = max(2, size // 28)
    for y in range(size):
        for x in range(size):
            d = ((x - cx) ** 2 + (y - cy) ** 2) ** 0.5
            if ring_r - ring_t <= d <= ring_r:
                set_px(x, y, 255, 255, 255)
            elif d < ring_r - ring_t:
                # Glass tint.
                set_px(x, y, 255, 255, 255, 40)

    # Lens handle.
    handle_w = max(2, size // 18)
    for i in range(ring_r - ring_t, ring_r + ring_t + int(size * 0.16)):
        x = cx + int(i * 0.707)
        y = cy + int(i * 0.707)
        for dx in range(-handle_w // 2, handle_w // 2 + 1):
            for dy in range(-handle_w // 2, handle_w // 2 + 1):
                set_px(x + dx, y + dy, 255, 255, 255)

    return bytes(px)


def main() -> None:
    for points, scale in SIZES:
        size = points * scale
        name = f"icon_{points}x{points}{'@2x' if scale == 2 else ''}.png"
        _write_png(ICONSET / name, _draw(size), size, size)
        print(f"wrote {ICONSET / name} ({size}x{size})")
    print("\nNext: iconutil -c icns ClipLens.iconset -o ClipLens/ClipLens.icns")


if __name__ == "__main__":
    main()
