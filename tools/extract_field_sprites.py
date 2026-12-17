#!/usr/bin/env python3
"""Turn Kazuko's plates into field sprites for the Godot prototype.

The fire mage file is a chunky SNES sprite drawn on a 12x grid over a grey
checker. Sampling the center of each cell is exact: it is the sprite as drawn.
The other three plates are larger paintings. They are fitted to the fire
mage's height so the four classes stand together on the map.
"""

from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
MEDIA = Path("/cursor/stores/bc-16d3da59-643e-4ca2-b0ca-3f01923dab10/media")
OUT = ROOT / "art" / "sprites"
UI = ROOT / "art" / "ui"
FIELD_HEIGHT = 96  # one wasteland screen is 864px tall; this keeps a field sprite small


def is_plate_bg(c):
    # Checker and paper behind the plates. Saturated pixels and the dark outline stay.
    if max(c) - min(c) > 22:
        return False
    return c[0] >= 88


def extract_plate(name, height):
    im = Image.open(MEDIA / name).convert("RGB")
    w, h = im.size
    px = im.load()
    seen = bytearray(w * h)
    stack = []
    for x in range(w):
        stack.append((x, 0))
        stack.append((x, h - 1))
    for y in range(h):
        stack.append((0, y))
        stack.append((w - 1, y))
    while stack:
        x, y = stack.pop()
        if x < 0 or y < 0 or x >= w or y >= h:
            continue
        i = y * w + x
        if seen[i] or not is_plate_bg(px[x, y]):
            continue
        seen[i] = 1
        stack.append((x + 1, y))
        stack.append((x - 1, y))
        stack.append((x, y + 1))
        stack.append((x, y - 1))
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    op = out.load()
    for y in range(h):
        row = y * w
        for x in range(w):
            if not seen[row + x]:
                c = px[x, y]
                op[x, y] = (c[0], c[1], c[2], 255)
    crop = out.crop(out.getbbox())
    nw = max(1, round(crop.size[0] * (height / float(crop.size[1]))))
    return crop.resize((nw, height), Image.Resampling.BOX)


def up(im, scale):
    return im.resize((im.size[0] * scale, im.size[1] * scale), Image.Resampling.NEAREST)


PAL = {
    "k": (20, 12, 14, 255),
    "s": (196, 154, 112, 255),
    "e": (244, 236, 220, 255),
    "p": (24, 18, 16, 255),
    "h": (58, 48, 44, 255),
    "r": (92, 78, 64, 255),
    "R": (122, 104, 84, 255),
    "g": (86, 96, 62, 255),
    "b": (42, 32, 28, 255),
    "G": (96, 168, 64, 255),
    "D": (48, 110, 48, 255),
    "w": (236, 232, 224, 255),
    "n": (40, 36, 34, 255),
    "y": (232, 176, 48, 255),
    "c": (196, 48, 40, 255),
    "C": (232, 96, 72, 255),
    "t": (168, 112, 88, 255),
    "a": (120, 108, 100, 255),
    "f": (255, 148, 32, 255),
    "F": (255, 220, 96, 255),
    "u": (210, 180, 230, 255),
    "m": (150, 140, 132, 255),
}


def draw(rows, scale=1):
    height = len(rows)
    width = len(rows[0])
    im = Image.new("RGBA", (width * scale, height * scale), (0, 0, 0, 0))
    px = im.load()
    for y, row in enumerate(rows):
        if len(row) != width:
            raise SystemExit("ragged row")
        for x, ch in enumerate(row):
            if ch == ".":
                continue
            color = PAL[ch]
            for dy in range(scale):
                for dx in range(scale):
                    px[x * scale + dx, y * scale + dy] = color
    return im


def enemy():
    # Ash scavenger, person-sized, with a sack. Drawn to stand next to the classes.
    rows = [
        "......hhhhhh......",
        ".....hkkkkkkh.....",
        "....hkksseekh.....",
        "....hkksppkkh.....",
        ".....hkkkkkh......",
        "......hhhhhh......",
        ".....krrrrrrk.....",
        "....krRRRRRRrk....",
        "...krRRRgRRRrk....",
        "...krRRRgRRRrk....",
        "...krRRRRRRRrk....",
        "....krRRRRRRrk....",
        ".....krrrrrrk.....",
        ".....kbbbbbbk.....",
        ".....kbkkkkbk.....",
        "......kk..kk......",
        "......kk..kk......",
    ]
    return draw(rows, 4)


def animals():
    art = {
        "toad": [
            "....GGGGGG....",
            "...GGeeGGeeG..",
            "...GGppGGppG..",
            "....GGDDDDGG..",
            "...GGDDDDDDG..",
            "....GGGGGG....",
        ],
        "sheep": [
            "...wwwwww.....",
            "..wwwwwwww....",
            "..wwneeww.....",
            ".wwwnppnww....",
            "..wwwwwwww....",
            "...nn..nn.....",
        ],
        "chicken": [
            ".....cc.......",
            "....wwwwww....",
            "...wweewww....",
            "...wwppwww....",
            "....wwyyww....",
            ".....yyyy.....",
            ".....y.y......",
        ],
        "rat": [
            "....mmmm......",
            "...mmeemm.....",
            "...mmppmm.....",
            "..mmmmmmmtt...",
            "...mmmmmm.....",
            "....m..m......",
        ],
        "crab": [
            "cc........cc..",
            ".cc.CCCC.cc...",
            "..cCeeCeeC....",
            "..cCppCppC....",
            "...CCCCCC.....",
            "..c..c..c.....",
        ],
    }
    return {name: draw(rows, 4) for name, rows in art.items()}


def effects():
    flames = [
        [
            "..F.",
            ".fF.",
            "fFk.",
            ".k..",
        ],
        [
            ".F..",
            "fFf.",
            ".fk.",
            "..k.",
        ],
        [
            "..F.",
            ".Ff.",
            "kfF.",
            ".k..",
        ],
        [
            ".fF.",
            "Ffk.",
            ".fk.",
            "..k.",
        ],
    ]
    frames = [draw(rows, 1) for rows in flames]
    scale = 8
    sheet = Image.new("RGBA", (4 * 4 * scale, 4 * scale), (0, 0, 0, 0))
    for i, frame in enumerate(frames):
        big = up(frame, scale)
        sheet.paste(big, (i * big.size[0], 0))
    puffs = []
    for glyph in ("u", "w", "m", "k"):
        rows = [
            ".." + glyph + glyph + "..",
            "." + glyph + glyph + glyph + glyph + ".",
            "." + glyph + glyph + glyph + glyph + ".",
            ".." + glyph + glyph + "..",
        ]
        # rows are width 6. draw() uses DISPLAY already if I call draw.
        puffs.append(draw(rows, 6))
    pw = puffs[0].size[0]
    puff = Image.new("RGBA", (pw * 4, puffs[0].size[1]), (0, 0, 0, 0))
    for i, frame in enumerate(puffs):
        puff.paste(frame, (i * pw, 0))
    return sheet, puff


def panel():
    size = 48
    border = 12
    im = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    px = im.load()
    for y in range(size):
        for x in range(size):
            edge = min(x, y, size - 1 - x, size - 1 - y)
            if edge < 2:
                px[x, y] = (28, 18, 16, 255)
            elif edge < border:
                px[x, y] = (92, 64, 40, 255)
            else:
                px[x, y] = (32, 24, 28, 230)
    return im


def _paste_clipped(dest, src, x, y):
    if src.size[0] <= 0 or src.size[1] <= 0:
        return
    left = max(0, -x)
    top = max(0, -y)
    right = min(src.size[0], dest.size[0] - x)
    bottom = min(src.size[1], dest.size[1] - y)
    if right <= left or bottom <= top:
        return
    piece = src.crop((left, top, right, bottom))
    dest.alpha_composite(piece, (x + left, y + top))


def _step_frame(src, direction):
    """Shift the boots so a standing plate reads as a step. The upper body stays."""
    frame = src.copy()
    width, height = frame.size
    leg = int(height * 0.72)
    boots = src.crop((0, leg, width, height))
    px = frame.load()
    for y in range(leg, height):
        for x in range(width):
            px[x, y] = (0, 0, 0, 0)
    mid = max(1, width // 2)
    left = boots.crop((0, 0, mid, boots.size[1]))
    right = boots.crop((mid, 0, width, boots.size[1]))
    if direction < 0:
        _paste_clipped(frame, left, -1, leg + 3)
        _paste_clipped(frame, right, mid + 1, leg - 2)
    else:
        _paste_clipped(frame, left, 1, leg - 2)
        _paste_clipped(frame, right, mid - 1, leg + 3)
    return frame


def walk_sheet(stand):
    # Frame 0 is the plate, unchanged. Frames 1 and 2 are the two steps.
    left = _step_frame(stand, -1)
    right = _step_frame(stand, 1)
    width, height = stand.size
    sheet = Image.new("RGBA", (width * 3, height), (0, 0, 0, 0))
    sheet.paste(stand, (0, 0))
    sheet.paste(left, (width, 0))
    sheet.paste(right, (width * 2, 0))
    return sheet


def fit_height(im, height):
    nw = max(1, round(im.size[0] * (height / float(im.size[1]))))
    return im.resize((nw, height), Image.Resampling.NEAREST)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    UI.mkdir(parents=True, exist_ok=True)
    for src, dest in (
        ("fire-mage.png", "fire_mage.png"),
        ("witch.png", "witch.png"),
        ("illusionist.png", "illusionist.png"),
        ("thief.png", "thief.png"),
    ):
        sprite = extract_plate(src, FIELD_HEIGHT)
        sheet = walk_sheet(sprite)
        sheet.save(OUT / dest)
        print(dest, "stand", sprite.size, "sheet", sheet.size)
    enemy().save(OUT / "ash_scavenger.png")
    for name, im in animals().items():
        im.save(OUT / f"{name}.png")
    flame, puff = effects()
    flame.save(OUT / "flame.png")
    puff.save(OUT / "puff.png")
    panel().save(UI / "panel.png")
    # Preview strip for a quick look.
    preview = Image.new("RGBA", (900, 220), (90, 78, 68, 255))
    x = 16
    for name in ("fire_mage", "witch", "illusionist", "thief", "ash_scavenger", "toad", "sheep", "chicken", "rat", "crab"):
        sprite = Image.open(OUT / f"{name}.png")
        preview.alpha_composite(sprite, (x, 200 - sprite.size[1]))
        x += sprite.size[0] + 12
    preview.save("/tmp/sprite_strip.png")
    print("wrote", OUT)


if __name__ == "__main__":
    main()
