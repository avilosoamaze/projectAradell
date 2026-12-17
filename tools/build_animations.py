#!/usr/bin/env python3
"""Build directional walk sheets and the spell effects for the wasteland prototype.

Walk sheets are eight rows by four columns:

    rows: south, southeast, east, northeast, north, northwest, west, southwest
    cols: stand, step A, step B, strike

South stand and the two south steps are Kazuko's plate, unchanged. The other
facings are turned from that plate so the costume stays the one on the map.
West-facing rows are mirrors of the east-facing rows. Spell strips live in
art/sprites/fx and are played by scripts/zone.gd.
"""

from pathlib import Path

from PIL import Image, ImageOps

ROOT = Path(__file__).resolve().parents[1]
SPRITES = ROOT / "art" / "sprites"
WALK = SPRITES / "walk"
FX = SPRITES / "fx"

CLASSES = ("fire_mage", "witch", "illusionist", "thief")
ROWS = ("s", "se", "e", "ne", "n", "nw", "w", "sw")
# Sampled from the plates so a turned head matches the hair already drawn.
HAIR = {
    "fire_mage": (72, 70, 71, 255),
    "witch": (236, 214, 156, 255),
    "illusionist": (129, 86, 49, 255),
    "thief": (114, 77, 46, 255),
}
# Face windows on the south plate, in frame pixels. North paints hair over these.
FACE = {
    "fire_mage": (18, 18, 40, 40),
    "witch": (14, 28, 50, 48),
    "illusionist": (16, 30, 52, 48),
    "thief": (10, 28, 38, 44),
}


def is_skin(color):
    red, green, blue, alpha = color
    if alpha < 180 or red < 160 or green < 105 or blue > 205:
        return False
    return (red - blue) > 25 and red + 15 >= green


def face_cells(image):
    pixels = image.load()
    width, height = image.size
    seen = bytearray(width * height)
    best = None
    target_x = width * 0.5
    target_y = height * 0.33
    limit = int(height * 0.56)
    for y in range(limit):
        for x in range(width):
            start = y * width + x
            if seen[start] or not is_skin(pixels[x, y]):
                continue
            stack = [(x, y)]
            seen[start] = 1
            cells = []
            while stack:
                cx, cy = stack.pop()
                cells.append((cx, cy))
                for nx, ny in ((cx - 1, cy), (cx + 1, cy), (cx, cy - 1), (cx, cy + 1)):
                    if nx < 0 or ny < 0 or nx >= width or ny >= height or ny >= limit:
                        continue
                    mark = ny * width + nx
                    if seen[mark] or not is_skin(pixels[nx, ny]):
                        continue
                    seen[mark] = 1
                    stack.append((nx, ny))
            if len(cells) < 12:
                continue
            mean_x = sum(point[0] for point in cells) / len(cells)
            mean_y = sum(point[1] for point in cells) / len(cells)
            dist = (mean_x - target_x) ** 2 + (mean_y - target_y) ** 2
            if best is None or dist < best[0]:
                best = (dist, cells)
    if best is None:
        return []
    return best[1]


def _keep_pixel(color):
    red, green, blue, alpha = color
    if alpha < 160:
        return True
    # Cyan rim on the illusionist. Eye whites are bright in every channel.
    if green > 180 and blue > 180 and red < 140:
        return True
    if green > red + 25 and green > blue and green > 70:
        return True
    if blue > red + 30 and blue > 90 and green < 150:
        return True
    return False


def _cover_pixel(color):
    """Skin, eyes, and pupils. Hair that is already the right color is left alone."""
    if _keep_pixel(color):
        return False
    if is_skin(color):
        return True
    red, green, blue, alpha = color
    if alpha < 160:
        return False
    if min(red, green, blue) > 165:
        return True
    if max(red, green, blue) < 58:
        return True
    if blue > 70 and blue > red and green < blue + 50 and red < 190:
        return True
    return False


def _paint_window(image, window, hair):
    pixels = image.load()
    width, height = image.size
    x0, y0, x1, y1 = window
    for y in range(max(0, y0), min(height, y1 + 1)):
        for x in range(max(0, x0), min(width, x1 + 1)):
            color = pixels[x, y]
            if not _cover_pixel(color):
                continue
            edge = False
            for nx, ny in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
                if nx < 0 or ny < 0 or nx >= width or ny >= height or pixels[nx, ny][3] < 40:
                    edge = True
                    break
            if edge:
                continue
            pixels[x, y] = hair


def hide_face(image, class_id, front=False):
    """Cover the face with the plate's own hair color."""
    out = image.copy()
    hair = HAIR[class_id]
    if front:
        _paint_window(out, FACE[class_id], hair)
        return out
    cells = face_cells(out)
    if not cells:
        return out
    xs = [point[0] for point in cells]
    ys = [point[1] for point in cells]
    _paint_window(out, (min(xs) - 2, min(ys) - 2, max(xs) + 2, max(ys) + 4), hair)
    return out


def side_profile(frame):
    source = frame.load()
    width, height = frame.size
    out = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    dest = out.load()
    head_limit = int(height * 0.50)
    for y in range(height):
        xs = [x for x in range(width) if source[x, y][3] > 40]
        if not xs:
            continue
        left, right = xs[0], xs[-1]
        span = right - left + 1
        band = left + int(span * 0.36)
        columns = [source[x, y] for x in range(max(left, band), right + 1)]
        run = max(4, int(span * (0.52 if y < head_limit else 0.66)))
        start = right - run + 1
        last = len(columns) - 1
        for i in range(run):
            sample = min(last, int(round(i / max(1, run - 1) * last)))
            x = start + i
            if 0 <= x < width:
                dest[x, y] = columns[sample]
    return out


def blit(dest, src, x, y):
    if src.size[0] <= 0 or src.size[1] <= 0:
        return
    left = max(0, -x)
    top = max(0, -y)
    right = min(src.size[0], dest.size[0] - x)
    bottom = min(src.size[1], dest.size[1] - y)
    if right <= left or bottom <= top:
        return
    dest.alpha_composite(src.crop((left, top, right, bottom)), (x + left, y + top))


def skew_front(frame, pixels=8):
    width, height = frame.size
    source = frame.load()
    wide = Image.new("RGBA", (width + pixels + 4, height), (0, 0, 0, 0))
    dest = wide.load()
    for y in range(height):
        shift = int(pixels * (height - y) / float(height))
        for x in range(width):
            color = source[x, y]
            if color[3] < 40:
                continue
            dest[x + shift, y] = color
    crop = wide.crop(wide.getbbox())
    canvas = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    if crop.size[0] > width:
        crop = crop.resize((width, crop.size[1]), Image.Resampling.NEAREST)
    blit(canvas, crop, (width - crop.size[0]) // 2, height - crop.size[1])
    return canvas


def walk_pair(stand):
    """Two steps. The boots swap and the body bobs, which is the field cycle."""
    width, height = stand.size
    frames = []
    for shift in (4, -4):
        frame = Image.new("RGBA", (width, height), (0, 0, 0, 0))
        bob = 2
        blit(frame, stand, 0, -bob)
        cut = int(height * 0.74)
        boots = stand.crop((0, cut, width, height))
        # Clear the bobbed boots, then plant a shifted pair.
        px = frame.load()
        for y in range(cut - bob, height):
            if y < 0:
                continue
            for x in range(width):
                px[x, y] = (0, 0, 0, 0)
        blit(frame, boots, shift, cut - 1)
        frames.append(frame)
    return frames


def lean(stand, dx, dy):
    width, height = stand.size
    out = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    cut = int(height * 0.64)
    blit(out, stand.crop((0, cut, width, height)), 0, cut)
    blit(out, stand.crop((0, 0, width, cut)), dx, dy)
    return out


def load_south(class_id):
    image = Image.open(SPRITES / f"{class_id}.png").convert("RGBA")
    frame_w = image.size[0] // 3
    height = image.size[1]
    return [image.crop((i * frame_w, 0, (i + 1) * frame_w, height)) for i in range(3)]


def mirror_row(frames):
    return [ImageOps.mirror(frame) for frame in frames]


def build_walk(class_id):
    south = load_south(class_id)
    stand = south[0]
    side = side_profile(stand)
    front_diag = skew_front(stand, 9)
    away = hide_face(side, class_id, front=False)
    back = hide_face(stand, class_id, front=True)
    unique = {
        "s": south + [lean(stand, 0, 5)],
        "se": [front_diag, *walk_pair(front_diag), lean(front_diag, 4, 3)],
        "e": [side, *walk_pair(side), lean(side, 6, 0)],
        "ne": [away, *walk_pair(away), lean(away, 4, -2)],
        "n": [back, *walk_pair(back), lean(back, 0, -4)],
    }
    unique["sw"] = mirror_row(unique["se"])
    unique["w"] = mirror_row(unique["e"])
    unique["nw"] = mirror_row(unique["ne"])
    frame_w, height = stand.size
    sheet = Image.new("RGBA", (frame_w * 4, height * len(ROWS)), (0, 0, 0, 0))
    for row, name in enumerate(ROWS):
        for col, frame in enumerate(unique[name]):
            if frame.size != stand.size:
                raise SystemExit(f"{class_id} {name} col {col} is {frame.size}")
            sheet.paste(frame, (col * frame_w, row * height))
    # South stand and both south steps stay on the plate.
    for col in range(3):
        crop = sheet.crop((col * frame_w, 0, (col + 1) * frame_w, height))
        if crop.tobytes() != south[col].tobytes():
            raise SystemExit(f"{class_id} south frame {col} drifted off the plate")
    return sheet


def draw(rows, palette, scale):
    height = len(rows)
    width = len(rows[0])
    image = Image.new("RGBA", (width * scale, height * scale), (0, 0, 0, 0))
    pixels = image.load()
    for y, row in enumerate(rows):
        if len(row) != width:
            raise SystemExit(f"ragged effect row {y}: {row}")
        for x, ch in enumerate(row):
            if ch == ".":
                continue
            if ch not in palette:
                raise SystemExit(f"unknown ink {ch}")
            color = palette[ch]
            for dy in range(scale):
                for dx in range(scale):
                    pixels[x * scale + dx, y * scale + dy] = color
    return image


def strip(frames):
    width = sum(frame.size[0] for frame in frames)
    height = frames[0].size[1]
    image = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    x = 0
    for frame in frames:
        image.paste(frame, (x, 0))
        x += frame.size[0]
    return image


INK = {
    "k": (24, 12, 16, 255),
    "F": (255, 228, 120, 255),
    "f": (255, 140, 36, 255),
    "r": (210, 48, 28, 255),
    "w": (255, 248, 236, 255),
    "u": (186, 110, 235, 255),
    "p": (98, 42, 150, 255),
    "y": (255, 206, 72, 255),
    "g": (72, 196, 96, 255),
    "a": (168, 156, 140, 255),
    "A": (96, 86, 74, 255),
    "c": (120, 230, 255, 255),
    "b": (64, 150, 230, 255),
    "s": (214, 220, 230, 255),
    "n": (40, 36, 34, 255),
}


def fx_sheets():
    scale = 4
    sheets = {}

    def frames(bank, scale_override=scale):
        return [draw(rows, INK, scale_override) for rows in bank]

    fire = [
        [
            "......F.......",
            ".....FfF......",
            "....Ffffk.....",
            "....Ffrfk.....",
            ".....Ffk......",
            "......k.......",
            "..............",
            "..............",
        ],
        [
            ".......F......",
            "......Fff.....",
            ".....Ffffk....",
            ".....Frffk....",
            "......Ffk.....",
            ".......k......",
            "..............",
            "..............",
        ],
        [
            ".....FF.......",
            "....FffF......",
            "...Fffffk.....",
            "....Ffrfk.....",
            ".....Ffk......",
            "......k.......",
            "..............",
            "..............",
        ],
        [
            "......F.......",
            ".....FFf......",
            "....ffFfk.....",
            "....Frffk.....",
            ".....rfk......",
            "......k.......",
            "..............",
            "..............",
        ],
    ]
    sheets["fire"] = strip(frames(fire))
    sheets["cinder"] = strip(frames([
        [
            "......w.......",
            "...w.FkF.w....",
            ".....Fwf......",
            "..w..FkF..w...",
            ".....fwF......",
            "...w.FkF.w....",
            "......w.......",
            "..............",
        ],
        [
            "..............",
            "......F.......",
            ".....FfF......",
            "....Ffffk.....",
            ".....Ffk......",
            "......k.......",
            "..............",
            "..............",
        ],
        [
            "..............",
            ".......F......",
            "......Fff.....",
            ".....Fffrk....",
            "......Ffk.....",
            ".......k......",
            "..............",
            "..............",
        ],
        [
            "..............",
            "......FF......",
            ".....Fffk.....",
            "......Frk.....",
            ".......k......",
            "..............",
            "..............",
            "..............",
        ],
    ]))
    wild = []
    for nudge in (0, 1, 0, 2):
        row = ["." * 24 for _ in range(10)]
        # Three tongues. nudge lifts the middle one.
        tongues = ((2, 0), (9, nudge), (16, 0))
        for ox, lift in tongues:
            glyph = [
                "F.",
                "fF",
                "fk",
                "k.",
            ]
            for gy, grow in enumerate(glyph):
                y = 1 + gy - min(lift, 1)
                for gx, ch in enumerate(grow):
                    if ch == ".":
                        continue
                    x = ox + gx
                    if 0 <= y < 10 and 0 <= x < 24:
                        line = list(row[y])
                        line[x] = ch
                        row[y] = "".join(line)
        wild.append(row)
    sheets["wildfire"] = strip(frames(wild))
    pillar = []
    for phase in range(4):
        rows = []
        for y in range(20):
            line = ["."] * 12
            width = 2 + ((y + phase) % 3)
            cx = 6 + (1 if (y // 3 + phase) % 2 == 0 else -1)
            for dx in range(-width, width + 1):
                x = cx + dx
                if 0 <= x < 12:
                    if abs(dx) == width:
                        line[x] = "k"
                    elif y < 4:
                        line[x] = "F"
                    elif y < 12:
                        line[x] = "f" if (x + phase) % 2 == 0 else "F"
                    else:
                        line[x] = "r" if abs(dx) > 1 else "f"
            rows.append("".join(line))
        pillar.append(rows)
    sheets["conflagration"] = strip(frames(pillar))
    coal = []
    for phase in range(4):
        hot = "F" if phase % 2 == 0 else "f"
        coal.append([
            "..kFk..",
            ".k" + hot + "f" + hot + "k.",
            ".kf" + ("F" if phase != 2 else "f") + "fk.",
            "..kfk..",
            "...k...",
        ])
    sheets["kindle"] = strip(frames(coal))
    sheets["ember"] = sheets["kindle"]
    rune = []
    spokes = (
        [(3, 1), (4, 3), (3, 5), (1, 4), (1, 2)],
        [(5, 2), (4, 4), (2, 5), (1, 3), (2, 1)],
        [(4, 1), (5, 3), (4, 5), (2, 4), (2, 2)],
        [(2, 1), (4, 2), (5, 4), (3, 5), (1, 3)],
    )
    for marks in spokes:
        rows = [["."] * 8 for _ in range(8)]
        for x in range(8):
            rows[0][x] = "k"
            rows[7][x] = "k"
        for y in range(8):
            rows[y][0] = "k"
            rows[y][7] = "k"
        rows[0][0] = rows[0][7] = rows[7][0] = rows[7][7] = "."
        for x, y in marks:
            rows[y][x] = "u"
        rows[3][3] = rows[3][4] = rows[4][3] = rows[4][4] = "p"
        rune.append(["".join(line) for line in rows])
    sheets["hex"] = strip(frames(rune))
    ash = []
    for marks in spokes:
        rows = [["."] * 8 for _ in range(8)]
        for x, y in marks:
            rows[y][x] = "a"
        rows[1][2] = "A"
        rows[6][5] = "A"
        rows[3][3] = rows[4][4] = "k"
        ash.append(["".join(line) for line in rows])
    sheets["ash_hex"] = strip(frames(ash))
    rings = []
    for gaps in range(4):
        rows = [["."] * 12 for _ in range(12)]
        cx = cy = 5
        for y in range(12):
            for x in range(12):
                d = (x - cx) ** 2 + (y - cy) ** 2
                if 10 <= d <= 18:
                    if gaps and (x + y + gaps) % (5 - gaps) == 0:
                        continue
                    rows[y][x] = "y" if d < 14 else "k"
        rings.append(["".join(line) for line in rows])
    sheets["dispel"] = strip(frames(rings))
    clouds = []
    puffs = ("u", "w", "a", "k")
    for i, ink in enumerate(puffs):
        span = 4 + i
        rows = [["."] * 12 for _ in range(12)]
        for y in range(6 - i, 6 + span // 2):
            for x in range(6 - span // 2, 6 + span // 2):
                if 0 <= x < 12 and 0 <= y < 12:
                    if abs(x - 6) + abs(y - 6) < span:
                        rows[y][x] = ink
        clouds.append(["".join(line) for line in rows])
    sheets["polymorph"] = strip(frames(clouds))
    eyes = [
        ["..kk....kk..", ".kwk.kk.kwk.", ".kpk.kk.kpk.", "..kk....kk.."],
        ["..kk....kk..", ".kpk.kk.kpk.", ".kkk.kk.kkk.", "..kk....kk.."],
        ["............", "..kk....kk..", ".krk.kk.krk.", "..kk....kk.."],
        ["..kk....kk..", ".kwk.kk.kwk.", ".krk.kk.krk.", "..kk....kk.."],
    ]
    sheets["glower"] = strip(frames(eyes))
    motes = []
    for lift in range(4):
        rows = [["."] * 12 for _ in range(12)]
        for i, x in enumerate((2, 5, 8)):
            y = 9 - lift - (i % 2)
            if 0 <= y < 12:
                rows[y][x] = "g"
                if y > 0:
                    rows[y - 1][x] = "w"
        motes.append(["".join(line) for line in rows])
    sheets["unhex"] = strip(frames(motes))
    ghosts = []
    for phase in range(4):
        rows = [["."] * 14 for _ in range(10)]
        for i, ox in enumerate((1, 5, 9)):
            ink = "c" if (i + phase) % 2 == 0 else "w"
            for y in range(2, 8):
                rows[y][ox] = ink
                rows[y][ox + 2] = ink
            rows[2][ox + 1] = ink
            rows[7][ox + 1] = ink
        ghosts.append(["".join(line) for line in rows])
    sheets["image"] = strip(frames(ghosts))
    splits = []
    for gap in (1, 2, 3, 4):
        rows = [["."] * 14 for _ in range(12)]
        for y in range(1, 11):
            rows[y][7 - gap] = "c"
            rows[y][6 + gap] = "w"
        splits.append(["".join(line) for line in rows])
    sheets["double"] = strip(frames(splits))
    brackets = []
    for inset in (1, 2, 3, 2):
        rows = [["."] * 12 for _ in range(12)]
        for t in range(4):
            rows[inset][inset + t] = "w"
            rows[inset][11 - inset - t] = "w"
            rows[11 - inset][inset + t] = "w"
            rows[11 - inset][11 - inset - t] = "w"
            rows[inset + t][inset] = "c"
            rows[inset + t][11 - inset] = "c"
            rows[11 - inset - t][inset] = "c"
            rows[11 - inset - t][11 - inset] = "c"
        brackets.append(["".join(line) for line in rows])
    sheets["echo"] = strip(frames(brackets))
    arrows = []
    for x0 in (1, 3, 5, 7):
        rows = [["."] * 12 for _ in range(8)]
        for i in range(4):
            x = x0 + i
            if x < 12:
                rows[3][x] = "c"
                rows[4][x] = "w"
        tip = min(11, x0 + 4)
        rows[2][tip] = "w"
        rows[5][tip] = "w"
        rows[3][min(11, tip + 1)] = "w"
        rows[4][min(11, tip + 1)] = "w"
        arrows.append(["".join(line) for line in rows])
    sheets["redirect"] = strip(frames(arrows))
    slash = []
    arcs = (
        [(2, 8), (3, 6), (4, 5), (6, 4), (8, 3), (10, 3), (12, 4)],
        [(3, 10), (4, 8), (6, 6), (8, 5), (10, 4), (12, 5), (13, 7)],
        [(4, 12), (6, 11), (8, 9), (10, 7), (12, 6), (13, 8), (14, 10)],
        [(6, 13), (8, 12), (10, 10), (12, 8), (13, 6), (12, 4), (10, 3)],
    )
    for arc in arcs:
        rows = [["."] * 16 for _ in range(16)]
        for x, y in arc:
            rows[y][x] = "w"
            if y + 1 < 16:
                rows[y + 1][x] = "s"
            if x > 0:
                rows[y][x - 1] = "k"
        slash.append(["".join(line) for line in rows])
    sheets["slash"] = strip(frames(slash))
    bomb = []
    for radius in (1, 2, 3, 2):
        rows = [["."] * 12 for _ in range(12)]
        for y in range(12):
            for x in range(12):
                d = abs(x - 5) + abs(y - 5)
                if d == radius:
                    rows[y][x] = "y"
                elif d == radius - 1 and radius > 1:
                    rows[y][x] = "f"
                elif d < radius - 1:
                    rows[y][x] = "F"
        bomb.append(["".join(line) for line in rows])
    sheets["bomb"] = strip(frames(bomb))
    smoke = []
    for ink in ("a", "A", "n", "k"):
        rows = [["."] * 10 for _ in range(10)]
        for y in range(3, 8):
            for x in range(3, 8):
                if abs(x - 5) + abs(y - 5) <= 3:
                    rows[y][x] = ink
        smoke.append(["".join(line) for line in rows])
    sheets["fizzle"] = strip(frames(smoke))
    return sheets


def preview(walks, effects):
    ground = (62, 52, 46, 255)
    width = 0
    for class_id, sheet in walks.items():
        frame_w = sheet.size[0] // 4
        width += frame_w * 4 + 18
    image = Image.new("RGBA", (width, 96 * 8 + 8), ground)
    x = 8
    for class_id in CLASSES:
        sheet = walks[class_id]
        image.alpha_composite(sheet, (x, 4))
        x += sheet.size[0] // 4 * 4 + 18
    image.save("/tmp/aradell-walk-preview.png")
    names = list(effects)
    cell_w = max(frame.size[0] for frame in effects.values()) + 8
    cell_h = max(frame.size[1] for frame in effects.values()) + 8
    cols = 6
    rows = (len(names) + cols - 1) // cols
    board = Image.new("RGBA", (cols * cell_w, rows * cell_h), ground)
    for i, name in enumerate(names):
        board.alpha_composite(effects[name], ((i % cols) * cell_w + 4, (i // cols) * cell_h + 4))
    board.save("/tmp/aradell-fx-preview.png")


def main():
    WALK.mkdir(parents=True, exist_ok=True)
    FX.mkdir(parents=True, exist_ok=True)
    walks = {}
    for class_id in CLASSES:
        sheet = build_walk(class_id)
        path = WALK / f"{class_id}.png"
        sheet.save(path)
        walks[class_id] = sheet
        print(class_id, sheet.size)
    effects = fx_sheets()
    for name, image in effects.items():
        image.save(FX / f"{name}.png")
        print("fx", name, image.size)
    preview(walks, effects)


if __name__ == "__main__":
    main()
