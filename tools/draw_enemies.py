#!/usr/bin/env python3
"""Ash Rat and Ash Scavenger in the same pixel language as the class plates.

One-pixel ink, flat shade bands, and the same eye construction as the
field heroes. The rat is a field creature, shorter than a class. The
scavenger stands at the class height: a pointed hood, a flared torn cloak,
and a sack.
"""

from pathlib import Path

from PIL import Image

OUT = Path(__file__).resolve().parents[1] / "art" / "sprites"
INK = (28, 22, 20, 255)

SKIN = (236, 176, 112, 255)
SKIN_DK = (188, 124, 74, 255)
EYE_W = (248, 242, 230, 255)
PUPIL = (32, 26, 24, 255)

FUR = (142, 130, 118, 255)
FUR_LT = (188, 174, 156, 255)
FUR_DK = (86, 76, 68, 255)
SOOT = (54, 46, 42, 255)
EAR = (198, 126, 110, 255)
NOSE = (150, 84, 80, 255)

CLOAK = (124, 98, 72, 255)
CLOAK_LT = (168, 136, 98, 255)
CLOAK_DK = (76, 58, 42, 255)
HOOD = (108, 90, 74, 255)
HOOD_LT = (146, 122, 96, 255)
HOOD_DK = (66, 54, 44, 255)
HAIR = (92, 68, 48, 255)
SACK = (178, 148, 90, 255)
SACK_DK = (126, 96, 54, 255)
SACK_LT = (214, 186, 124, 255)
ROPE = (150, 110, 62, 255)
BOOT = (98, 64, 40, 255)
BOOT_DK = (60, 36, 22, 255)
PATCH = (96, 112, 76, 255)
ASH = (196, 184, 164, 255)


class Pix:
    def __init__(self, width, height):
        self.w = width
        self.h = height
        self.im = Image.new("RGBA", (width, height), (0, 0, 0, 0))
        self.px = self.im.load()

    def put(self, x, y, color):
        if 0 <= int(x) < self.w and 0 <= int(y) < self.h and color is not None:
            self.px[int(x), int(y)] = color

    def rect(self, x0, y0, x1, y1, color):
        for y in range(y0, y1):
            for x in range(x0, x1):
                self.put(x, y, color)

    def span(self, y, x0, x1, color):
        if 0 <= y < self.h:
            for x in range(x0, x1 + 1):
                self.put(x, y, color)

    def disc(self, cx, cy, rx, ry, color):
        for y in range(int(cy - ry) - 1, int(cy + ry) + 2):
            for x in range(int(cx - rx) - 1, int(cx + rx) + 2):
                if rx <= 0 or ry <= 0:
                    continue
                if ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 <= 1:
                    self.put(x, y, color)

    def stroke(self):
        marks = []
        for y in range(self.h):
            for x in range(self.w):
                if self.px[x, y][3] < 40:
                    continue
                for nx, ny in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
                    if nx < 0 or ny < 0 or nx >= self.w or ny >= self.h or self.px[nx, ny][3] < 40:
                        marks.append((nx, ny))
        for x, y in marks:
            if 0 <= x < self.w and 0 <= y < self.h and self.px[x, y][3] < 40:
                self.px[x, y] = INK


def eye(s, x, y):
    s.rect(x, y, x + 4, y + 7, EYE_W)
    s.rect(x + 1, y + 2, x + 3, y + 6, PUPIL)
    s.put(x + 1, y + 1, EYE_W)


def ash_rat():
    s = Pix(64, 50)
    # Tail, a short ribbon curling up on the right.
    for i, (x, y) in enumerate((
        (42, 32), (46, 30), (50, 27), (54, 26), (57, 29), (56, 33), (52, 35),
    )):
        color = FUR if i < 3 else FUR_DK
        s.rect(x, y, x + 3, y + 2, color)
    # Body, low and round, lighter belly.
    s.disc(30, 32, 16, 11, FUR)
    s.disc(26, 34, 8, 7, FUR_LT)
    s.disc(38, 30, 6, 7, FUR_DK)
    # Head.
    s.disc(28, 18, 13, 11, FUR)
    s.disc(24, 18, 6, 6, FUR_LT)
    # Pointed ears.
    for ox, inner_x in ((12, 14), (38, 40)):
        s.span(4, ox + 3, ox + 5, FUR)
        s.span(5, ox + 2, ox + 6, FUR)
        s.span(6, ox + 1, ox + 7, FUR)
        s.span(7, ox + 1, ox + 7, FUR_DK if ox > 20 else FUR)
        s.span(8, ox, ox + 8, FUR)
        s.rect(inner_x, 6, inner_x + 3, 11, EAR)
    s.disc(30, 10, 5, 3, SOOT)
    eye(s, 20, 15)
    eye(s, 30, 15)
    # Muzzle.
    s.disc(27, 24, 5, 3, FUR_LT)
    s.put(25, 24, NOSE)
    s.put(28, 24, NOSE)
    for y, dx in ((23, 0), (25, 1)):
        s.put(14, y, SOOT)
        s.put(15, y, SOOT)
        s.put(40 + dx, y, SOOT)
        s.put(41 + dx, y, SOOT)
    # Paws on the ground line.
    s.disc(20, 42, 5, 3, FUR_DK)
    s.disc(36, 42, 5, 3, FUR)
    s.rect(16, 43, 25, 49, FUR_DK)
    s.rect(33, 43, 42, 49, FUR)
    for x in (17, 20, 23, 34, 37, 40):
        s.put(x, 48, SOOT)
    s.stroke()
    return s.im


def ash_scavenger():
    s = Pix(64, 96)
    # Hood. A point, then a cowl that frames the face the way hair frames a class.
    hood = {
        1: (30, 33, HOOD_DK),
        2: (28, 35, HOOD_DK),
        3: (26, 37, HOOD),
        4: (24, 39, HOOD),
        5: (22, 41, HOOD),
        6: (20, 42, HOOD),
        7: (18, 43, HOOD_LT),
        8: (17, 44, HOOD),
    }
    for y, (a, b, color) in hood.items():
        s.span(y, a, b, color)
    for y in range(9, 22):
        s.span(y, 15, 46, HOOD if y < 16 else HOOD_DK)
        s.span(y, 16, 24, HOOD_LT)
    # Hair escaping the cowl on the scavenger's left.
    for y, a, b in ((14, 44, 49), (16, 45, 50), (18, 46, 51), (22, 47, 51), (26, 46, 50)):
        s.span(y, a, b, HAIR)
    # Face. Every row is filled so the cowl does not show through as stripes.
    face = (
        (20, 22, 40), (21, 21, 41), (22, 21, 41), (23, 21, 41),
        (24, 21, 41), (25, 21, 41), (26, 21, 41), (27, 22, 40),
        (28, 22, 40), (29, 22, 40), (30, 22, 40), (31, 23, 39),
        (32, 23, 39), (33, 24, 38), (34, 24, 38), (35, 25, 37),
        (36, 25, 37), (37, 26, 36), (38, 27, 35),
    )
    for y, a, b in face:
        s.span(y, a, b, SKIN)
        if y >= 32:
            s.span(y, a, a + 5, SKIN_DK)
    eye(s, 24, 24)
    eye(s, 33, 24)
    s.span(36, 29, 33, SKIN_DK)
    # Cloak, flared like a class robe, torn at the hem.
    for y in range(40, 90):
        t = (y - 40) / 48
        half = 11 + int(t * 12)
        if y > 78:
            half = 20 - (y - 78)
        left = 28 - half
        right = 30 + half
        s.span(y, left, right, CLOAK)
        s.span(y, left + 2, 26, CLOAK_LT)
        s.span(y, 36, right - 2, CLOAK_DK)
        s.span(y, 28, 31, CLOAK_DK)
    # Ragged hem and a hanging scrap.
    s.span(88, 12, 20, CLOAK)
    s.span(89, 13, 18, CLOAK_DK)
    s.span(90, 40, 48, CLOAK_LT)
    s.span(91, 42, 47, CLOAK)
    # Patch and stitches.
    s.rect(16, 68, 24, 78, PATCH)
    for y in range(68, 78, 2):
        s.put(16, y, HOOD_DK)
        s.put(23, y, HOOD_DK)
    # Rope belt.
    s.rect(14, 60, 46, 64, ROPE)
    s.put(24, 61, CLOAK_LT)
    s.put(25, 62, CLOAK_DK)
    # Sack, gathered at the neck, solid cloth with one shade band.
    sack = (
        (44, 44, 48), (45, 43, 49), (46, 42, 50), (47, 42, 51),
        (48, 41, 53), (49, 41, 54), (50, 40, 55), (51, 40, 56),
        (52, 40, 56), (53, 40, 57), (54, 40, 57), (55, 40, 57),
        (56, 40, 57), (57, 41, 57), (58, 41, 57), (59, 41, 56),
        (60, 41, 56), (61, 42, 56), (62, 42, 55), (63, 42, 55),
        (64, 43, 55), (65, 43, 54), (66, 44, 54), (67, 44, 53),
        (68, 45, 53), (69, 45, 52), (70, 46, 52), (71, 46, 51),
        (72, 47, 50),
    )
    for y, a, b in sack:
        s.span(y, a, b, SACK)
        s.span(y, a, a + 3, SACK_LT)
        s.span(y, b - 4, b, SACK_DK)
    s.rect(44, 42, 49, 48, ROPE)
    # Fists, the same skin as the face.
    s.rect(10, 66, 16, 75, SKIN)
    s.rect(10, 71, 16, 75, SKIN_DK)
    s.rect(46, 70, 52, 78, SKIN_DK)
    # Boots.
    s.rect(16, 86, 26, 96, BOOT)
    s.rect(16, 93, 26, 96, BOOT_DK)
    s.rect(32, 86, 43, 96, BOOT)
    s.rect(32, 93, 43, 96, BOOT_DK)
    s.put(19, 88, CLOAK_LT)
    s.put(35, 88, CLOAK_LT)
    # Ash on the hem.
    for x, y in ((18, 84), (22, 86), (40, 85), (15, 80), (44, 82)):
        s.put(x, y, ASH)
    s.stroke()
    return s.im


def main():
    rat = ash_rat()
    scav = ash_scavenger()
    rat.save(OUT / "rat.png")
    scav.save(OUT / "ash_scavenger.png")
    print("rat", rat.size, "scavenger", scav.size)


if __name__ == "__main__":
    main()
