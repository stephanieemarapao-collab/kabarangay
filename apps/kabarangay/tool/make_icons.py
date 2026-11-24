"""Draws the KaBarangay app icon (the in-app emblem) as PNG files.

No image libraries needed. Run from apps/kabarangay:  python tool/make_icons.py
Writes the Android launcher PNGs, the web icons and the favicon.
"""
import math
import os
import struct
import zlib

TEAL_TOP = (0x16, 0xB8, 0xAE)    # KbColors.teal500
TEAL_BOTTOM = (0x0B, 0x8A, 0x7E)  # KbColors.teal700
HOUSE = (0x0F, 0xA9, 0x9A)       # KbColors.teal600
WHITE = (255, 255, 255)


def shield_polygon():
    """Material 'shield' outline in a 24x24 box (pointed top, round sides)."""
    pts = [(12, 1), (21, 5), (21, 11)]
    # right curve down to the tip: cubic from (21,11) to (12,23)
    for i in range(1, 17):
        t = i / 16
        p0, p1, p2, p3 = (21, 11), (21, 16.55), (17.16, 21.74), (12, 23)
        pts.append(tuple((1 - t) ** 3 * a + 3 * (1 - t) ** 2 * t * b + 3 * (1 - t) * t * t * c + t ** 3 * d
                         for a, b, c, d in zip(p0, p1, p2, p3)))
    for i in range(1, 17):
        t = i / 16
        p0, p1, p2, p3 = (12, 23), (6.84, 21.74), (3, 16.55), (3, 11)
        pts.append(tuple((1 - t) ** 3 * a + 3 * (1 - t) ** 2 * t * b + 3 * (1 - t) * t * t * c + t ** 3 * d
                         for a, b, c, d in zip(p0, p1, p2, p3)))
    pts.append((3, 5))
    return pts


HOUSE_POLY = [(10, 20), (10, 14), (14, 14), (14, 20), (19, 20), (19, 12), (22, 12),
              (12, 3), (2, 12), (5, 12), (5, 20)]


def inside(poly, x, y):
    c = False
    n = len(poly)
    for i in range(n):
        x1, y1 = poly[i]
        x2, y2 = poly[(i + 1) % n]
        if (y1 > y) != (y2 > y) and x < (x2 - x1) * (y - y1) / (y2 - y1) + x1:
            c = not c
    return c


def draw(size, *, rounded=True, glyph_scale=0.62):
    """RGBA pixels: teal tile (rounded or full-bleed) with the emblem."""
    ss = 3  # supersampling
    radius = 0.26 if rounded else 0.0
    shield = shield_polygon()
    # emblem size relative to the tile, centred
    s_scale = glyph_scale / (22 / 24)  # shield is 22 units tall
    h_scale = s_scale * 0.48
    rows = []
    for py in range(size):
        row = bytearray()
        for px in range(size):
            acc = [0.0, 0.0, 0.0, 0.0]
            for sy in range(ss):
                for sx in range(ss):
                    u = (px + (sx + 0.5) / ss) / size
                    v = (py + (sy + 0.5) / ss) / size
                    # tile mask
                    if rounded:
                        dx = max(radius - u, 0, u - (1 - radius))
                        dy = max(radius - v, 0, v - (1 - radius))
                        if dx * dx + dy * dy > radius * radius:
                            continue
                    t = v
                    col = tuple(TEAL_TOP[k] * (1 - t) + TEAL_BOTTOM[k] * t for k in range(3))
                    # emblem coordinates in 24-unit space, centred at (12,12)
                    gx = 12 + (u - 0.5) * 24 / s_scale
                    gy = 12 + (v - 0.5) * 24 / s_scale
                    if inside(shield, gx, gy):
                        col = WHITE
                        hx = 12 + (u - 0.5) * 24 / h_scale
                        hy = 11.5 + (v - 0.52) * 24 / h_scale
                        if inside(HOUSE_POLY, hx, hy):
                            col = HOUSE
                    acc[0] += col[0]; acc[1] += col[1]; acc[2] += col[2]; acc[3] += 255
            n = ss * ss
            a = acc[3] / n
            if a == 0:
                row += bytes((0, 0, 0, 0))
            else:
                f = acc[3] / 255
                row += bytes((round(acc[0] / f), round(acc[1] / f), round(acc[2] / f), round(a)))
        rows.append(bytes(row))
    return rows


def write_png(path, rows, size):
    raw = b''.join(b'\x00' + r for r in rows)
    def chunk(t, d):
        return struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d) & 0xffffffff)
    png = b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', size, size, 8, 6, 0, 0, 0)) \
        + chunk(b'IDAT', zlib.compress(raw, 9)) + chunk(b'IEND', b'')
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, 'wb') as f:
        f.write(png)
    print('wrote', path)


here = os.path.dirname(os.path.abspath(__file__))
app = os.path.dirname(here)
res = os.path.join(app, 'android', 'app', 'src', 'main', 'res')

# Android launcher (older phones): rounded tile
for folder, px in [('mipmap-mdpi', 48), ('mipmap-hdpi', 72), ('mipmap-xhdpi', 96),
                   ('mipmap-xxhdpi', 144), ('mipmap-xxxhdpi', 192)]:
    write_png(os.path.join(res, folder, 'ic_launcher.png'), draw(px), px)

# Web: normal icons rounded; maskable icons full-bleed with the emblem in the safe zone
web = os.path.join(app, 'web')
for name, px, rounded, g in [('icons/Icon-192.png', 192, True, 0.62), ('icons/Icon-512.png', 512, True, 0.62),
                             ('icons/Icon-maskable-192.png', 192, False, 0.5),
                             ('icons/Icon-maskable-512.png', 512, False, 0.5),
                             ('favicon.png', 32, True, 0.66)]:
    write_png(os.path.join(web, name), draw(px, rounded=rounded, glyph_scale=g), px)
