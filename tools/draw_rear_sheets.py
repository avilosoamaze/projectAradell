#!/usr/bin/env python3
"""Draw new three-frame back sheets for the four classes.

These are original drawings. They are not built from art/sprites/back.
Up, up-left, and up-right play art/sprites/rear/{class}.png. The front
sheets stay the smooth cycle: frame 0 is the plate, and only the boots
change in the two steps.
"""

from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "art" / "sprites" / "rear"

INK = (22, 22, 22, 255)
SKIN = (253, 190, 120, 255)
SKIN_DK = (214, 145, 86, 255)

# Colors taken from the front plates.
MAGE_HAIR = (72, 70, 71, 255)
MAGE_HAIR_DK = (48, 46, 48, 255)
MAGE_HAIR_LT = (96, 94, 95, 255)
MAGE_ROBE = (103, 43, 57, 255)
MAGE_ROBE_DK = (67, 29, 38, 255)
MAGE_ROBE_LT = (132, 62, 74, 255)
GOLD = (188, 135, 55, 255)
GOLD_LT = (214, 168, 78, 255)
BOOT = (140, 78, 40, 255)
BOOT_DK = (78, 46, 26, 255)
FLAME_Y = (252, 214, 72, 255)
FLAME_O = (236, 93, 27, 255)
FLAME_R = (190, 48, 22, 255)

WITCH_HAT = (83, 72, 94, 255)
WITCH_HAT_DK = (58, 50, 70, 255)
WITCH_HAT_LT = (112, 98, 124, 255)
BLONDE = (196, 154, 96, 255)
BLONDE_DK = (156, 112, 68, 255)
BLONDE_LT = (224, 190, 130, 255)
GREEN = (86, 111, 52, 255)
GREEN_DK = (48, 78, 40, 255)
GREEN_LT = (118, 146, 70, 255)
HEM = (236, 224, 192, 255)
HEM_DK = (196, 180, 150, 255)

BROWN = (129, 86, 49, 255)
BROWN_DK = (86, 54, 30, 255)
BROWN_LT = (164, 112, 64, 255)
CAPE = (254, 252, 237, 255)
CAPE_DK = (214, 206, 184, 255)
CAPE_LT = (255, 255, 246, 255)
CYAN = (84, 252, 254, 255)
CYAN_DK = (48, 170, 176, 255)

BAND = (55, 95, 163, 255)
BAND_DK = (32, 58, 103, 255)
BAND_LT = (78, 124, 190, 255)
TUNIC = (133, 122, 62, 255)
TUNIC_DK = (96, 86, 40, 255)
TUNIC_LT = (164, 150, 82, 255)
STEEL = (210, 210, 210, 255)
STEEL_DK = (150, 150, 150, 255)


class Sheet:
    def __init__(self, width, height):
        self.w = width
        self.h = height
        self.im = Image.new("RGBA", (width, height), (0, 0, 0, 0))
        self.px = self.im.load()

    def put(self, x, y, color):
        if 0 <= x < self.w and 0 <= y < self.h and color is not None:
            self.px[x, y] = color

    def disc(self, cx, cy, rx, ry, color):
        for y in range(int(cy - ry) - 1, int(cy + ry) + 2):
            for x in range(int(cx - rx) - 1, int(cx + rx) + 2):
                if ry <= 0 or rx <= 0:
                    continue
                if ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 <= 1.0:
                    self.put(x, y, color)

    def trap(self, y0, y1, left0, right0, left1, right1, color):
        span = max(1, y1 - y0 - 1)
        for y in range(y0, y1):
            t = (y - y0) / span
            left = int(round(left0 + (left1 - left0) * t))
            right = int(round(right0 + (right1 - right0) * t))
            for x in range(left, right + 1):
                self.put(x, y, color)

    def rect(self, x0, y0, x1, y1, color):
        for y in range(y0, y1):
            for x in range(x0, x1):
                self.put(x, y, color)

    def stroke(self, color):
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
                self.px[x, y] = color


def shade(x, cx, base, dark, light):
    if abs(x - cx) <= 1:
        return dark
    if x < cx - 2:
        return light
    return base


def boots(sheet, cx, ground, phase, width=7, gap=4):
    """One foot stays on the ground. The other lifts. The body above does not move."""
    left = cx - gap - width
    right = cx + gap
    if phase == 0:
        pairs = ((left, ground, False), (right, ground, False))
    elif phase > 0:
        pairs = ((left - 2, ground, True), (right + 1, ground, False))
    else:
        pairs = ((left - 1, ground, False), (right + 2, ground, True))
    for x0, sole, lifted in pairs:
        top = sole - (9 if lifted else 7)
        sheet.rect(x0, top, x0 + width, sole, BOOT)
        sheet.rect(x0, top, x0 + 2, sole, BOOT_DK)
        sheet.rect(x0, sole - 2, x0 + width, sole, BOOT_DK)


def flame(sheet, x, y):
    pix = [
        "  yy  ",
        " yyyy ",
        "yyoyyo",
        " yoor ",
        " oor  ",
        "  r   ",
    ]
    colors = {"y": FLAME_Y, "o": FLAME_O, "r": FLAME_R}
    for dy, row in enumerate(pix):
        for dx, ch in enumerate(row):
            if ch in colors:
                sheet.put(x + dx, y + dy, colors[ch])


def fire_mage(phase):
    s = Sheet(55, 96)
    cx = 30
    for y in range(34, 90):
        t = (y - 34) / 55
        half = int(13 + t * 11)
        for x in range(cx - half, cx + half):
            s.put(x, y, shade(x, cx, MAGE_ROBE, MAGE_ROBE_DK, MAGE_ROBE_LT))
        s.put(cx - half, y, GOLD)
        s.put(cx + half - 1, y, GOLD)
    s.rect(cx - 16, 86, cx + 16, 89, GOLD)
    s.rect(cx - 16, 87, cx + 16, 88, GOLD_LT)
    # Sleeves hang at the sides. The raised hand is the one that holds the flame.
    s.trap(36, 58, cx - 18, cx - 10, cx - 22, cx - 12, MAGE_ROBE_DK)
    s.rect(cx - 22, 54, cx - 15, 61, SKIN)
    s.rect(cx - 22, 54, cx - 20, 61, SKIN_DK)
    s.trap(30, 40, cx + 10, cx + 16, cx + 16, cx + 22, MAGE_ROBE)
    s.rect(cx + 16, 26, cx + 23, 35, SKIN)
    s.rect(cx + 16, 26, cx + 18, 35, SKIN_DK)
    flame(s, cx + 16, 16)
    # Hair covers the whole head. There is no face on this side.
    s.disc(cx, 20, 14, 15, MAGE_HAIR)
    s.disc(cx - 4, 16, 6, 8, MAGE_HAIR_LT)
    for y in range(8, 32):
        s.put(cx, y, MAGE_HAIR_DK)
        s.put(cx + 1, y, MAGE_HAIR_DK)
    for dx, dy in ((-6, 6), (0, 4), (6, 6), (-10, 12), (10, 12)):
        s.disc(cx + dx, dy, 3, 3, MAGE_HAIR_DK if dx > 0 else MAGE_HAIR)
    boots(s, cx, 96, phase)
    s.stroke(INK)
    return s.im


def witch(phase):
    s = Sheet(56, 96)
    cx = 28
    for y in range(44, 86):
        t = (y - 44) / 42
        half = int(12 + t * 8)
        for x in range(cx - half, cx + half):
            s.put(x, y, shade(x, cx, WITCH_HAT, WITCH_HAT_DK, WITCH_HAT_LT))
    # White hem, the same trim as the front cloak.
    for y in range(80, 88):
        half = 18 - (y - 80)
        for x in range(cx - half, cx + half):
            s.put(x, y, HEM if (x + y) % 5 else HEM_DK)
    # Pointed hat, seen from behind, with the green band and the brim.
    s.trap(2, 18, cx - 2, cx + 2, cx - 10, cx + 10, WITCH_HAT)
    s.rect(cx - 1, 2, cx + 2, 18, WITCH_HAT_DK)
    s.rect(cx - 8, 14, cx + 9, 18, GREEN)
    s.rect(cx - 8, 15, cx + 9, 16, GREEN_LT)
    s.disc(cx, 22, 20, 5, WITCH_HAT)
    s.disc(cx, 21, 16, 3, WITCH_HAT_LT)
    # Ear tips stick out past the brim. Only the back of each ear shows.
    s.disc(cx - 20, 20, 3, 4, WITCH_HAT_DK)
    s.disc(cx + 20, 20, 3, 4, WITCH_HAT_DK)
    # Hair falls down the back under the hat in uneven locks. No face.
    s.trap(24, 50, cx - 10, cx + 10, cx - 13, cx + 13, BLONDE)
    s.trap(42, 58, cx - 13, cx - 8, cx - 15, cx - 9, BLONDE_DK)
    s.trap(44, 60, cx + 8, cx + 13, cx + 9, cx + 15, BLONDE_LT)
    for y in range(26, 52):
        s.put(cx, y, BLONDE_DK)
        s.put(cx - 5, y, BLONDE_LT)
    # Bow on the back of the sash.
    s.disc(cx - 6, 64, 5, 3, GREEN)
    s.disc(cx + 6, 64, 5, 3, GREEN_DK)
    s.rect(cx - 2, 62, cx + 3, 68, GREEN_LT)
    s.trap(66, 76, cx - 3, cx - 1, cx - 5, cx - 2, GREEN)
    s.trap(66, 76, cx + 1, cx + 3, cx + 2, cx + 5, GREEN_DK)
    boots(s, cx, 96, phase)
    s.stroke(INK)
    return s.im


def illusionist(phase):
    s = Sheet(65, 96)
    cx = 32
    # Cape covers the back from the shoulders to the calves.
    for y in range(36, 88):
        t = (y - 36) / 51
        half = int(12 + t * 16)
        for x in range(cx - half, cx + half):
            s.put(x, y, shade(x, cx, CAPE, CAPE_DK, CAPE_LT))
    s.disc(cx, 22, 13, 14, BROWN)
    s.disc(cx - 4, 18, 6, 7, BROWN_LT)
    for y in range(10, 34):
        s.put(cx, y, BROWN_DK)
    s.disc(cx, 9, 5, 3, BROWN)
    boots(s, cx, 96, phase, width=8, gap=3)
    s.stroke(INK)
    s.stroke(CYAN)
    return s.im


def thief(phase):
    s = Sheet(59, 96)
    cx = 20
    # Tunic back. The scarf sits over the shoulders.
    for y in range(40, 70):
        half = 10 if y < 62 else 8
        for x in range(cx - half, cx + half):
            s.put(x, y, shade(x, cx, TUNIC, TUNIC_DK, TUNIC_LT))
    s.trap(34, 44, cx - 8, cx + 8, cx - 12, cx + 12, GREEN)
    s.rect(cx - 2, 36, cx + 3, 44, GREEN_DK)
    # Arms. The knife is in the left hand, which is on the right once turned around.
    s.rect(cx - 16, 42, cx - 10, 60, SKIN)
    s.rect(cx - 16, 42, cx - 14, 60, SKIN_DK)
    s.rect(cx + 10, 44, cx + 16, 62, SKIN)
    s.rect(cx + 14, 58, cx + 17, 74, STEEL)
    s.rect(cx + 13, 68, cx + 18, 74, STEEL_DK)
    s.rect(cx + 12, 56, cx + 17, 60, STEEL)
    # Hair, then the bandana tied at the back of the head.
    s.disc(cx, 24, 11, 12, BROWN)
    s.disc(cx - 3, 20, 5, 6, BROWN_LT)
    for y in range(16, 32):
        s.put(cx, y, BROWN_DK)
    for dx, dy in ((-7, 14), (0, 12), (6, 14), (9, 18)):
        s.disc(cx + dx, dy, 3, 3, BROWN)
    s.rect(cx - 10, 22, cx + 11, 27, BAND)
    s.rect(cx - 10, 23, cx + 11, 24, BAND_LT)
    # Knot and tails, center of the back of the head.
    s.rect(cx - 2, 20, cx + 3, 28, BAND_DK)
    s.rect(cx - 4, 26, cx - 1, 34, BAND)
    s.rect(cx + 2, 26, cx + 5, 33, BAND_LT)
    # Legs under the tunic, then boots planted on the same ground as the front.
    s.rect(cx - 8, 66, cx - 2, 78, SKIN_DK)
    s.rect(cx + 2, 66, cx + 8, 78, SKIN)
    boots(s, cx, 85, phase, width=6, gap=2)
    s.stroke(INK)
    return s.im


DRAW = {
    "fire_mage": fire_mage,
    "witch": witch,
    "illusionist": illusionist,
    "thief": thief,
}


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for name, draw in DRAW.items():
        frames = [draw(phase) for phase in (0, 1, -1)]
        width, height = frames[0].size
        sheet = Image.new("RGBA", (width * 3, height), (0, 0, 0, 0))
        for index, frame in enumerate(frames):
            sheet.paste(frame, (index * width, 0))
        # The head and cloak stay put. Only the stride changes.
        cut = 64 if name == "thief" else 72
        stand = frames[0].crop((0, 0, width, cut))
        for frame in frames[1:]:
            if frame.crop((0, 0, width, cut)).tobytes() != stand.tobytes():
                raise SystemExit(f"{name} upper body moved between steps")
        if frames[1].tobytes() == frames[0].tobytes() or frames[1].tobytes() == frames[2].tobytes():
            raise SystemExit(f"{name} walk frames are not distinct")
        sheet.save(OUT / f"{name}.png")
        print(name, sheet.size)


if __name__ == "__main__":
    main()
