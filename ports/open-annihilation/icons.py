"""Draws OSSys's own icons for Open Annihilation, in place of the project's, which are not used: they stand for the
project's own releases. The game carries five pictures as files: its window's, and the two its main menu's Settings
and Library buttons draw, each at 256 pixels and at 512.

python3 -I icons.py <the game's branding directory>

A dark round-cornered plate with two arrowheads that face each other, one orange and one blue; for Settings a gear
stands below them, for the Library three bars. Needs the standard library alone. GPL-3.0-only, as the game.
"""
import math
import os
import struct
import sys
import zlib

SUB = 3  # A pixel is this many samples each way.
PLATE, RIM = (31, 38, 48), (92, 106, 124)
ORANGE, BLUE, PALE = (240, 132, 36), (64, 156, 232), (214, 220, 228)


def plate(x, y, inset):
    """Inside the plate's shape, a square with round corners, `inset` in from the picture's edge."""
    half, corner = 0.5 - inset, 0.16 - inset / 2
    dx, dy = max(abs(x - 0.5) - half + corner, 0), max(abs(y - 0.5) - half + corner, 0)
    return dx * dx + dy * dy <= corner * corner


def arrowhead(x, y, left, centre, size):
    """A solid arrowhead that points right from `left`, notched at the back."""
    along, off = (x - left) / size, abs(y - centre) / size
    return off <= 0.5 and 0.3 - off * 0.6 <= along <= 1 - off * 1.4


def gear(x, y, cx, cy, r):
    dx, dy = x - cx, y - cy
    d, a = math.hypot(dx, dy), math.atan2(dy, dx)
    return r * 0.38 <= d <= (r if math.cos(8 * a) > 0 else r * 0.76)


def bars(x, y, cx, cy, r):
    return abs(x - cx) <= r * 1.5 and any(abs(y - cy - k * r * 0.72) <= r * 0.23 for k in (-1, 0, 1))


def colour(x, y, badge):
    if not plate(x, y, 0.03):
        return None
    if not plate(x, y, 0.065):
        return RIM
    centre, size = (0.5, 0.40) if badge is None else (0.36, 0.32)
    if arrowhead(x, y, 0.5 - 0.02 - size, centre, size) and x < 0.485:
        return ORANGE
    if arrowhead(1 - x, y, 0.5 - 0.02 - size, centre, size) and x > 0.515:
        return BLUE
    if badge is not None and badge(x, y, 0.5, 0.715, 0.15):
        return PALE
    return PLATE


def draw(size, badge):
    n, rows = size * SUB, []
    for py in range(size):
        row = bytearray()
        for px in range(size):
            found = [colour((px * SUB + i + 0.5) / n, (py * SUB + j + 0.5) / n, badge) for i in range(SUB) for j in range(SUB)]
            shown = [c for c in found if c]
            row += bytes(sum(c[k] for c in shown) // len(shown) if shown else 0 for k in range(3))
            row.append(255 * len(shown) // len(found))
        rows.append(bytes(row))
    return rows


def write_png(path, rows):
    def chunk(kind, body):
        return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body))
    size = len(rows)
    with open(path, "wb") as out:
        out.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0))
                  + chunk(b"IDAT", zlib.compress(b"".join(b"\0" + r for r in rows), 9)) + chunk(b"IEND", b""))


for name, badge, sizes in (("", None, (256,)), ("-settings", gear, (256, 512)), ("-mods", bars, (256, 512))):
    for size in sizes:
        write_png(os.path.join(sys.argv[1], f"open-annihilation{name}-{size}.png"), draw(size, badge))
