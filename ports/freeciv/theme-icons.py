"""Draws OSSys's own icons into the pictures of Freeciv's SDL 2 theme, in place of those the release took from
Ubuntu's Human icon theme. Those are under the Creative Commons Attribution-ShareAlike licence, which cannot be
combined with the GPL inside one picture: the two curved arrows, the arrows left and right, the turn's gear, the city
manager's monitor, the disks with an arrow (Save and Load), the light bulb and the warning sign. The scroll bars'
arrows, which look like the same set's, are drawn here too. Each has the size and place of the one it replaces, and
the four forms of a button: plain, pointed at, pressed and greyed.

python3 -I theme-icons.py <the release's data/themes/gui-sdl2/human> <where to write the pictures>

Needs the standard library alone. GPL-2.0-or-later, as Freeciv.
"""
import math
import os
import struct
import sys
import zlib

SUB = 5  # A pixel is this many samples each way.


def read_png(path):
    """The picture as (width, height, rows of RGBA bytearrays). 8-bit RGBA, not interlaced, is all there is here."""
    data = open(path, "rb").read()
    at, packed = 8, b""
    while at < len(data):
        size, kind = struct.unpack(">I4s", data[at:at + 8])
        body = data[at + 8:at + 8 + size]
        if kind == b"IHDR":
            width, height, depth, colour, _, _, interlace = struct.unpack(">IIBBBBB", body)
            if (depth, colour, interlace) != (8, 6, 0):
                raise SystemExit(f"{path}: not an 8-bit RGBA picture")
        elif kind == b"IDAT":
            packed += body
        at += size + 12
    raw, stride, rows, above = zlib.decompress(packed), width * 4, [], bytearray(width * 4)
    for y in range(height):
        start = y * (stride + 1)
        how, row = raw[start], bytearray(raw[start + 1:start + 1 + stride])
        for i in range(stride):
            a = row[i - 4] if i >= 4 else 0
            b = above[i]
            c = above[i - 4] if i >= 4 else 0
            if how == 1:
                add = a
            elif how == 2:
                add = b
            elif how == 3:
                add = (a + b) // 2
            elif how == 4:
                p = a + b - c
                add = min((abs(p - a), 0, a), (abs(p - b), 1, b), (abs(p - c), 2, c))[2]
            else:
                add = 0
            row[i] = (row[i] + add) & 255
        rows.append(row)
        above = row
    return width, height, rows


def write_png(path, width, height, rows):
    def chunk(kind, body):
        return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body))
    raw = b"".join(b"\0" + bytes(row) for row in rows)
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0))
                + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))


class Shape:
    """A polygon in an icon's own pixels, sampled once: for each pixel, how much of it is the edge and how much inside."""

    def __init__(self, size, points, edge=1.0):
        self.cover = {}
        lines = list(zip(points, points[1:] + points[:1]))
        for y in range(size):
            for x in range(size):
                rim = inner = 0
                for j in range(SUB * SUB):
                    px, py = x + (j % SUB + .5) / SUB, y + (j // SUB + .5) / SUB
                    inside, near = False, 1e9
                    for (ax, ay), (bx, by) in lines:
                        if (ay > py) != (by > py) and px < (bx - ax) * (py - ay) / (by - ay) + ax:
                            inside = not inside
                        dx, dy = bx - ax, by - ay
                        t = max(0, min(1, ((px - ax) * dx + (py - ay) * dy) / (dx * dx + dy * dy or 1)))
                        near = min(near, math.hypot(ax + t * dx - px, ay + t * dy - py))
                    if inside:
                        if near < edge:
                            rim += 1
                        else:
                            inner += 1
                if rim or inner:
                    self.cover[x, y] = rim / SUB ** 2, inner / SUB ** 2
        ys = [p[1] for p in points]
        self.top, self.height = min(ys), max(ys) - min(ys) or 1


def over(rows, x, y, colour, alpha):
    """Lays a colour over a pixel."""
    row, i = rows[y], x * 4
    under = row[i + 3] / 255 * (1 - alpha)
    total = alpha + under
    if total > 0:
        for k in range(3):
            row[i + k] = round((colour[k] * alpha + row[i + k] * under) / total)
    row[i + 3] = round(total * 255)


def draw(rows, ox, oy, shape, edge, top, bottom):
    """Draws a shape with its edge's colour and a fill that goes from one colour at its top to another at its foot."""
    for (x, y), (rim, inner) in shape.cover.items():
        t = max(0, min(1, (y + .5 - shape.top) / shape.height))
        fill = [a + (b - a) * t for a, b in zip(top, bottom)]
        both = rim + inner
        over(rows, ox + x, oy + y, [(e * rim + f * inner) / both for e, f in zip(edge, fill)], both)


def clear(rows, ox, oy, width, height):
    for y in range(oy, oy + height):
        rows[y][ox * 4:(ox + width) * 4] = bytes(width * 4)


def grey(colour):
    return [colour[0] * .3 + colour[1] * .59 + colour[2] * .11] * 3


def flip(points, size):
    return [(size - x, y) for x, y in points]


def turned(points):
    """The same upside down, in a square of 24."""
    return [(x, 24 - y) for x, y in points]


def arc(cx, cy, r, start, end, steps=10):
    """Points along a circle, in degrees, clockwise from the right as the picture is seen."""
    return [(cx + r * math.cos(math.radians(start + (end - start) * i / steps)),
             cy + r * math.sin(math.radians(start + (end - start) * i / steps))) for i in range(steps + 1)]


def box(x0, y0, x1, y1, r=0):
    if not r:
        return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]
    return (arc(x0 + r, y0 + r, r, 180, 270, 4) + arc(x1 - r, y0 + r, r, 270, 360, 4)
            + arc(x1 - r, y1 - r, r, 0, 90, 4) + arc(x0 + r, y1 - r, r, 90, 180, 4))


# The four forms of a button, as (edge, top, bottom).
ORANGE = [((176, 84, 20), (255, 186, 112), (243, 132, 44)), ((190, 84, 8), (255, 176, 84), (250, 122, 16)),
          ((150, 62, 0), (246, 140, 40), (214, 98, 4)), ((92, 92, 92), (176, 176, 176), (132, 132, 132))]
GREEN = [((52, 120, 16), (164, 226, 92), (98, 184, 34)), ((52, 128, 8), (156, 234, 72), (88, 196, 16)),
         ((36, 96, 0), (112, 196, 36), (66, 152, 6)), ((72, 72, 72), (150, 150, 150), (106, 106, 106))]


def buttons(folder, to):
    width, height, rows = read_png(os.path.join(folder, "theme_buttons.png"))

    def place(row, column, form):
        return 1 + 97 * column + 24 * form, 1 + 25 * row

    curved = arc(14, 20.5, 12.5, 180, 270) + [(14, 3), (22.5, 10.5), (14, 18)] + arc(14, 20.5, 7.5, 270, 180)
    right = [(5, 9.5), (11.5, 9.5), (11.5, 5.5), (18.5, 12), (11.5, 18.5), (11.5, 14.5), (5, 14.5)]
    for row, points, colours in ((2, curved, GREEN), (3, flip(curved, 24), ORANGE),
                                 (4, flip(right, 24), ORANGE), (5, right, ORANGE)):
        shape = Shape(24, points)
        for form, colour in enumerate(colours):
            x, y = place(row, 0, form)
            clear(rows, x, y, 24, 24)
            draw(rows, x, y, shape, *colour)

    # The gear and the monitor are on the theme's yellow button, whose plain ground is that of the empty one (row 13).
    # Its rim, which differs from form to form, is left as it is.
    ground_x, ground_y = place(13, 1, 0)
    ground = [[rows[ground_y + y][(ground_x + x) * 4:(ground_x + x) * 4 + 4] for x in range(24)] for y in range(24)]

    def blank(x, y, form):
        for dy in range(4, 20):
            for dx in range(4, 20):
                if math.hypot(dx - 11.5, dy - 11.5) < 9.6:
                    pixel = ground[dy][dx]
                    if form == 3:
                        pixel = bytes(round(v) for v in grey(pixel)) + bytes([pixel[3]])
                    rows[y + dy][(x + dx) * 4:(x + dx) * 4 + 4] = pixel

    teeth = []
    for i in range(8):
        middle = i * 45
        for angle, r in ((-15, 5.2), (-9, 7.6), (9, 7.6), (15, 5.2)):
            teeth.append((12 + r * math.cos(math.radians(middle + angle)), 12 + r * math.sin(math.radians(middle + angle))))
    gear, hub = Shape(24, teeth, .8), Shape(24, arc(12, 12, 2.4, 0, 360, 16), .7)
    case, screen = Shape(24, box(5, 5.5, 19, 15.5, 1.2), 1), Shape(24, box(7, 7.5, 17, 13.5), .5)
    foot = Shape(24, [(10.5, 15), (13.5, 15), (13.5, 16.5), (16, 18), (8, 18), (10.5, 16.5)], .5)
    for form in range(4):
        dark, lit = ((44, 40, 34), (112, 104, 92)) if form != 3 else ((50, 50, 50), (110, 110, 110))
        x, y = place(9, 0, form)
        blank(x, y, form)
        draw(rows, x, y, gear, dark, lit, dark)
        light = (250, 212, 110) if form != 3 else (190, 190, 190)
        draw(rows, x, y, hub, dark, light, light)
        x, y = place(0, 1, form)
        blank(x, y, form)
        draw(rows, x, y, foot, dark, lit, dark)
        draw(rows, x, y, case, dark, lit, lit)
        glass = ((156, 200, 232), (84, 132, 176)) if form != 3 else ((190, 190, 190), (140, 140, 140))
        draw(rows, x, y, screen, dark, *glass)

    disk = Shape(24, [(4, 4), (21, 4), (23, 6), (23, 23), (4, 23)])
    shutter, slot, label = Shape(24, box(9, 5, 19, 10.5), .4), Shape(24, box(15.5, 6, 17.5, 9.5), .3), Shape(24, box(7, 13, 20, 22), .6)
    down = [(3.5, 1), (8.5, 1), (8.5, 6), (11.5, 6), (6, 12.5), (.5, 6), (3.5, 6)]
    up = [(x, 13.5 - y) for x, y in down]
    for row, arrow in ((5, Shape(24, down)), (6, Shape(24, up))):
        for form in range(4):
            x, y = place(row, 1, form)
            clear(rows, x, y, 24, 24)
            tone = (lambda c: c) if form != 3 else grey
            draw(rows, x, y, disk, tone((24, 26, 44)), tone((82, 88, 130)), tone((46, 50, 84)))
            draw(rows, x, y, shutter, tone((90, 94, 104)), tone((214, 218, 226)), tone((160, 166, 178)))
            draw(rows, x, y, slot, tone((46, 50, 84)), tone((46, 50, 84)), tone((46, 50, 84)))
            draw(rows, x, y, label, tone((150, 152, 160)), tone((255, 255, 255)), tone((226, 228, 234)))
            draw(rows, x, y, arrow, *ORANGE[form])
    write_png(os.path.join(to, "theme_buttons.png"), width, height, rows)


def scrolls(folder, to):
    width, height, rows = read_png(os.path.join(folder, "theme_scrolls.png"))
    up = [(8, 4.5), (14, 11.5), (2, 11.5)]
    for row, points in enumerate((up, [(x, 16 - y) for x, y in up], [(16 - y, x) for x, y in up], [(y, x) for x, y in up])):
        shape = Shape(16, points)
        for form, colour in enumerate(ORANGE):
            x, y = 1 + 16 * form, 1 + 17 * row
            clear(rows, x, y, 16, 16)
            draw(rows, x, y, shape, *colour)
    write_png(os.path.join(to, "theme_scrolls.png"), width, height, rows)


def icons(folder, to):
    width, height, rows = read_png(os.path.join(folder, "icons.png"))
    x, y = 76, 1
    clear(rows, x, y, 14, 14)
    glass = Shape(14, arc(7, 5, 4.6, 130, 410, 20) + [(8.9, 10), (5.1, 10)], .8)
    draw(rows, x, y, glass, (196, 138, 24), (255, 252, 190), (255, 214, 60))
    draw(rows, x, y, Shape(14, box(5, 9.8, 9, 13.2, .8), .7), (84, 84, 92), (200, 200, 208), (120, 120, 130))
    x, y = 48, 34
    clear(rows, x, y, 32, 32)
    draw(rows, x, y, Shape(32, arc(16, 5, 2.4, 210, 330, 6) + arc(28, 26.5, 2.4, -30, 90, 6) + arc(4, 26.5, 2.4, 90, 210, 6), 1.3),
         (186, 74, 8), (255, 196, 96), (252, 138, 12))
    bone, dark = ((58, 50, 44), (250, 246, 236), (206, 200, 188)), ((40, 34, 30),) * 3
    draw(rows, x, y, Shape(32, box(13, 20, 19, 25.2, 1), .8), *bone)
    draw(rows, x, y, Shape(32, arc(16, 16.8, 5.4, 0, 360, 24), .9), *bone)
    for points in (arc(13.8, 17, 1.5, 0, 360, 12), arc(18.2, 17, 1.5, 0, 360, 12), [(16, 18.6), (17, 20.4), (15, 20.4)],
                   box(14.7, 22.2, 15.2, 24.6), box(16.8, 22.2, 17.3, 24.6)):
        draw(rows, x, y, Shape(32, points, .1), *dark)
    # (The label beside the icons said that some are from the Human theme: those two lines of it go.)
    for y in range(102, 134):
        rows[y][155 * 4:] = bytes((0, 0, 0, 255)) * (width - 155)
    write_png(os.path.join(to, "icons.png"), width, height, rows)


if __name__ == "__main__":
    for part in (buttons, scrolls, icons):
        part(*sys.argv[1:3])
