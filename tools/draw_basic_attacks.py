#!/usr/bin/env python3
"""Pixel clips for the free basic attacks.

Each sheet is four frames in a row, matching the other battle effects.
These clips are the attack visuals only. Battle idle stays on the class sheets.
"""

from pathlib import Path

from PIL import Image

OUT = Path(__file__).resolve().parents[1] / "art" / "sprites" / "fx"
INK = (28, 22, 20, 255)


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
        for y in range(int(y0), int(y1)):
            for x in range(int(x0), int(x1)):
                self.put(x, y, color)

    def disc(self, cx, cy, radius, color):
        r2 = radius * radius
        for y in range(int(cy - radius), int(cy + radius + 1)):
            for x in range(int(cx - radius), int(cx + radius + 1)):
                if (x - cx) * (x - cx) + (y - cy) * (y - cy) <= r2:
                    self.put(x, y, color)


def sheet(frames):
    width = sum(frame.w for frame in frames)
    height = max(frame.h for frame in frames)
    out = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    x = 0
    for frame in frames:
        out.paste(frame.im, (x, height - frame.h), frame.im)
        x += frame.w
    return out


def snap_frame(step):
    pix = Pix(24, 24)
    glow = [(255, 236, 170, 255), (255, 196, 72, 255), (255, 140, 40, 255), (255, 244, 210, 255)][step]
    pix.disc(12, 12, 3 + step, glow)
    pix.put(12, 12, (255, 255, 240, 255))
    if step >= 1:
        pix.put(12, 6, glow)
        pix.put(12, 18, glow)
        pix.put(6, 12, glow)
        pix.put(18, 12, glow)
    if step >= 2:
        pix.put(8, 8, (255, 220, 120, 255))
        pix.put(16, 8, (255, 220, 120, 255))
        pix.put(8, 16, (255, 220, 120, 255))
        pix.put(16, 16, (255, 220, 120, 255))
    return pix


def cat_frame(step):
    pix = Pix(32, 24)
    fur = (214, 132, 64, 255)
    fur_dk = (150, 82, 36, 255)
    belly = (236, 196, 140, 255)
    bob = [0, -1, 0, 1][step]
    # body
    pix.rect(8, 10 + bob, 24, 18 + bob, fur)
    pix.rect(10, 14 + bob, 22, 18 + bob, belly)
    # head
    pix.rect(20, 7 + bob, 30, 16 + bob, fur)
    pix.put(22, 5 + bob, fur)
    pix.put(23, 4 + bob, fur)
    pix.put(27, 5 + bob, fur)
    pix.put(28, 4 + bob, fur)
    pix.put(22, 6 + bob, (236, 150, 140, 255))
    pix.put(28, 6 + bob, (236, 150, 140, 255))
    pix.put(26, 10 + bob, (32, 26, 24, 255))
    pix.put(29, 12 + bob, (180, 70, 70, 255))
    # tail
    pix.put(7, 11 + bob, fur_dk)
    pix.put(5, 9 + bob, fur)
    pix.put(4, 8 + bob - step % 2, fur)
    # legs
    stride = step % 2
    pix.rect(11, 18 + bob, 14, 22 + bob - stride, fur_dk)
    pix.rect(18, 18 + bob, 21, 22 + bob - (1 - stride), fur_dk)
    # outline bits
    pix.put(20, 7 + bob, INK)
    pix.put(8, 10 + bob, INK)
    return pix


def spike_frame(step):
    pix = Pix(40, 20)
    length = 10 + step * 8
    purple = (132, 72, 196, 255)
    light = (196, 150, 240, 255)
    dark = (72, 36, 120, 255)
    mid = 10
    pix.rect(2, mid - 2, 8, mid + 3, dark)
    for i in range(length):
        half = max(1, 4 - i // 8)
        x = 6 + i
        for y in range(mid - half, mid + half + 1):
            pix.put(x, y, purple if y != mid else light)
        pix.put(x, mid - half, INK)
        pix.put(x, mid + half, INK)
    tip = 6 + length
    pix.put(tip, mid, light)
    pix.put(tip + 1, mid, (230, 210, 255, 255))
    return pix


def ice_frame(step):
    pix = Pix(28, 16)
    ice = (150, 214, 236, 255)
    core = (226, 246, 255, 255)
    shade = (72, 140, 180, 255)
    length = 12 + step * 3
    mid = 8
    for i in range(length):
        half = 3 if i < length - 4 else max(1, length - i)
        x = 4 + i
        for y in range(mid - half, mid + half + 1):
            pix.put(x, y, ice if abs(y - mid) else core)
        pix.put(x, mid - half, shade)
    pix.put(4 + length, mid, core)
    return pix


def lightning_frame(step):
    pix = Pix(32, 24)
    bolt = (255, 236, 96, 255)
    core = (255, 255, 230, 255)
    path = [(2, 6), (8, 10), (6, 12), (14, 16), (12, 18), (22, 14), (28, 18)]
    shift = step % 2
    for i in range(len(path) - 1):
        x0, y0 = path[i]
        x1, y1 = path[i + 1]
        steps = max(abs(x1 - x0), abs(y1 - y0), 1)
        for s in range(steps + 1):
            x = x0 + (x1 - x0) * s // steps
            y = y0 + (y1 - y0) * s // steps + shift
            pix.put(x, y, core)
            pix.put(x, y + 1, bolt)
            pix.put(x + 1, y, bolt)
    return pix


def rock_frame(step):
    pix = Pix(20, 20)
    stone = (132, 124, 112, 255)
    light = (176, 168, 150, 255)
    dark = (78, 72, 64, 255)
    cx, cy = 10, 10
    pix.disc(cx, cy, 6, stone)
    pix.disc(cx - 2, cy - 2, 2, light)
    pix.put(cx + 3, cy + 2, dark)
    pix.put(cx + 1, cy + 4, dark)
    # tumble marks
    pix.put(cx - 4 + step, cy + 1, dark)
    pix.put(4, 4 + (step % 3), (90, 84, 76, 180))
    return pix


def tornado_frame(step):
    pix = Pix(28, 36)
    wind = (186, 206, 214, 255)
    shade = (120, 146, 160, 255)
    core = (230, 240, 244, 255)
    sway = [-2, 0, 2, 0][step]
    for y in range(4, 34):
        width = 3 + (y // 6)
        cx = 14 + sway * (y // 10)
        for x in range(cx - width, cx + width + 1):
            pix.put(x, y, wind if (x + y + step) % 3 else shade)
        pix.put(cx, y, core)
    return pix


def dagger_frame(step):
    pix = Pix(28, 12)
    blade = (220, 226, 232, 255)
    edge = (150, 160, 172, 255)
    hilt = (120, 78, 42, 255)
    guard = (196, 164, 72, 255)
    reach = 10 + step * 3
    pix.rect(2, 4, 6, 8, hilt)
    pix.rect(6, 3, 8, 9, guard)
    for i in range(reach):
        pix.put(8 + i, 5, blade)
        pix.put(8 + i, 6, edge)
    pix.put(8 + reach, 5, (246, 248, 250, 255))
    return pix


def flame_frame(step):
    pix = Pix(24, 24)
    outer = (232, 92, 28, 255)
    mid = (255, 164, 40, 255)
    core = (255, 230, 120, 255)
    h = 8 + step * 2
    pix.disc(12, 16, 6, outer)
    pix.disc(12, 15, 4, mid)
    pix.rect(10, 16 - h, 15, 16, mid)
    pix.rect(11, 18 - h, 14, 15, core)
    pix.put(12, 14 - h, core)
    return pix


SHEETS = {
    "snap": snap_frame,
    "cat": cat_frame,
    "spikes": spike_frame,
    "ice_spike": ice_frame,
    "lightning": lightning_frame,
    "rock": rock_frame,
    "tornado": tornado_frame,
    "dagger": dagger_frame,
    "spark_flame": flame_frame,
}


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for name, maker in SHEETS.items():
        image = sheet([maker(step) for step in range(4)])
        image.save(OUT / ("%s.png" % name))
        print(name, image.size)


if __name__ == "__main__":
    main()
