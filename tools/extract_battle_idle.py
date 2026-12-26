#!/usr/bin/env python3
"""Cut the battle idle sheet into one transparent strip per class.

The source sheet has six rows, top to bottom: Fire Mage, Illusionist, Witch,
Thief, Sorceress, Voidling. Each row has four left-facing frames, then four
right-facing frames. The white field is removed. The caped boy's white cape
stays, because the flood fill stops at the outline. A leftover white halo is
peeled from the silhouette. Each strip is scaled to the 96px walk-cell height
and the matching walk-frame width so battle idle stays the same size as the
field sprites.
"""

from collections import deque
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
SOURCE = Path("/cursor/stores/self/internal/battle-idle/battle-idle-sheets.jpg")
OUT = ROOT / "art" / "sprites" / "battle_idle"
CLASSES = ("fire_mage", "illusionist", "witch", "thief", "sorceress", "voidling")
BANDS = ((22, 163), (189, 324), (349, 509), (534, 662), (697, 847), (859, 1023))
CELL_H = 96
WALK = ROOT / "art" / "sprites" / "walk"


def cut_background(arr: np.ndarray) -> np.ndarray:
    height, width, _ = arr.shape
    mx = arr.max(axis=2)
    mn = arr.min(axis=2)
    near_bg = (mn >= 228) & ((mx - mn) <= 28)
    seen = np.zeros((height, width), dtype=np.uint8)
    queue = deque()
    for x in range(width):
        queue.append((x, 0))
        queue.append((x, height - 1))
    for y in range(height):
        queue.append((0, y))
        queue.append((width - 1, y))
    while queue:
        x, y = queue.popleft()
        if x < 0 or y < 0 or x >= width or y >= height or seen[y, x]:
            continue
        if not near_bg[y, x]:
            continue
        seen[y, x] = 1
        queue.append((x + 1, y))
        queue.append((x - 1, y))
        queue.append((x, y + 1))
        queue.append((x, y - 1))
    rgba = np.zeros((height, width, 4), dtype=np.uint8)
    rgba[:, :, :3] = arr
    rgba[:, :, 3] = np.where(seen == 1, 0, 255)
    alpha = rgba[:, :, 3]
    fringe = (alpha == 255) & (mn >= 242) & ((mx - mn) <= 18)
    trans = alpha == 0
    touch = np.zeros_like(trans)
    touch[1:, :] |= trans[:-1, :]
    touch[:-1, :] |= trans[1:, :]
    touch[:, 1:] |= trans[:, :-1]
    touch[:, :-1] |= trans[:, 1:]
    rgba[:, :, 3] = np.where(fringe & touch, 0, alpha)
    return rgba


def _edge_mask(opaque: np.ndarray) -> np.ndarray:
    trans = ~opaque
    touch = np.zeros_like(trans)
    touch[1:, :] |= trans[:-1, :]
    touch[:-1, :] |= trans[1:, :]
    touch[:, 1:] |= trans[:, :-1]
    touch[:, :-1] |= trans[:, 1:]
    touch[1:, 1:] |= trans[:-1, :-1]
    touch[1:, :-1] |= trans[:-1, 1:]
    touch[:-1, 1:] |= trans[1:, :-1]
    touch[:-1, :-1] |= trans[1:, 1:]
    return opaque & touch


def peel_outline(rgba: np.ndarray, class_name: str) -> np.ndarray:
    """Strip the white halo left on the silhouette after the field is cut away."""
    out = rgba.copy()
    for _ in range(8):
        opaque = out[:, :, 3] >= 128
        edge = _edge_mask(opaque)
        rgb = out[:, :, :3].astype(np.int16)
        lum = rgb.mean(axis=2)
        sat = rgb.max(axis=2) - rgb.min(axis=2)
        mn = rgb.min(axis=2)
        if class_name == "illusionist":
            # Keep the designed cyan rim. Drop only a pale outer halo.
            drop = edge & (rgb[:, :, 0] >= 90) & (mn >= 80) & (lum >= 175)
        else:
            drop = edge & (
                ((lum >= 168) & (sat <= 78))
                | (mn >= 175)
                | ((lum >= 190) & (sat <= 40))
            )
        if class_name == "thief":
            # Silver dagger edges are bright, but they sit in a silver cluster.
            keep = np.zeros_like(drop)
            ys, xs = np.where(drop)
            height, width = drop.shape
            for y, x in zip(ys, xs):
                silver = 0
                for ny in range(max(0, y - 1), min(height, y + 2)):
                    for nx in range(max(0, x - 1), min(width, x + 2)):
                        if not opaque[ny, nx]:
                            continue
                        pr, pg, pb = (int(v) for v in rgb[ny, nx])
                        if (pr + pg + pb) / 3 >= 170 and max(pr, pg, pb) - min(pr, pg, pb) <= 24:
                            silver += 1
                if silver >= 3:
                    keep[y, x] = True
            drop = drop & ~keep
        if not drop.any():
            break
        out[:, :, 3] = np.where(drop, 0, out[:, :, 3])
    return out


def _opaque_bbox(rgba: np.ndarray) -> tuple[int, int, int, int] | None:
    ys, xs = np.where(rgba[:, :, 3] >= 128)
    if len(ys) == 0:
        return None
    return int(xs.min()), int(ys.min()), int(xs.max()), int(ys.max())


def scale_to_walk(frames: list[Image.Image], class_name: str) -> list[Image.Image]:
    walk = Image.open(WALK / ("%s.png" % class_name))
    cell_w = walk.size[0] // 4
    scaled: list[Image.Image] = []
    for facing in (frames[:4], frames[4:]):
        peak = 1
        cropped = []
        for frame in facing:
            arr = np.array(frame.convert("RGBA"))
            box = _opaque_bbox(arr)
            if box is None:
                cropped.append(frame)
                continue
            minx, miny, maxx, maxy = box
            crop = frame.crop((minx, miny, maxx + 1, maxy + 1))
            cropped.append(crop)
            peak = max(peak, crop.size[1])
        scale = CELL_H / float(peak)
        for crop in cropped:
            width = max(1, int(round(crop.size[0] * scale)))
            height = max(1, int(round(crop.size[1] * scale)))
            fitted = crop.resize((width, height), Image.Resampling.NEAREST)
            cell = Image.new("RGBA", (cell_w, CELL_H), (0, 0, 0, 0))
            x = max(0, (cell_w - fitted.size[0]) // 2)
            y = CELL_H - fitted.size[1]
            cell.paste(fitted, (x, y), fitted)
            scaled.append(cell)
    return scaled


def _is_white_outline(rgb: np.ndarray) -> bool:
    r, g, b = (int(v) for v in rgb[:3])
    mn = min(r, g, b) / 255.0
    sat = (max(r, g, b) - min(r, g, b)) / 255.0
    return mn >= 0.82 and sat <= 0.12


def clear_scaled_outline(rgba: np.ndarray, class_name: str) -> np.ndarray:
    """Remove leftover near-white outline pixels after the strip is scaled to walk size."""
    out = rgba.copy()
    frames = 8
    frame_w = out.shape[1] // frames
    frame_h = out.shape[0]
    for frame_i in range(frames):
        origin = frame_i * frame_w
        for _ in range(4):
            changed = False
            for y in range(frame_h):
                for x in range(frame_w):
                    px = origin + x
                    if out[y, px, 3] < 128:
                        continue
                    edge = False
                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        nx, ny = x + dx, y + dy
                        if nx < 0 or ny < 0 or nx >= frame_w or ny >= frame_h or out[ny, origin + nx, 3] < 128:
                            edge = True
                            break
                    if not edge:
                        continue
                    rgb = out[y, px, :3]
                    if class_name == "illusionist" and int(rgb[0]) <= 80 and int(rgb[1]) >= 180 and int(rgb[2]) >= 180:
                        continue
                    pale = int(rgb.min()) >= 200 and int(rgb.max()) - int(rgb.min()) <= 32
                    nbs = []
                    for dy in (-1, 0, 1):
                        for dx in (-1, 0, 1):
                            if dx == 0 and dy == 0:
                                continue
                            ny, nx = y + dy, x + dx
                            if 0 <= ny < frame_h and 0 <= nx < frame_w and out[ny, origin + nx, 3] >= 128:
                                nbs.append(out[ny, origin + nx, :3].astype(np.int16))
                    if pale and len(nbs) <= 3:
                        out[y, px, 3] = 0
                        changed = True
                        continue
                    if not _is_white_outline(rgb):
                        continue
                    usable = [nb for nb in nbs if not _is_white_outline(nb)]
                    if not usable:
                        out[y, px, 3] = 0
                    else:
                        pix = rgb.astype(np.int16)
                        usable.sort(key=lambda nb: int(np.abs(nb - pix).sum()))
                        out[y, px, :3] = usable[0].astype(np.uint8)
                    changed = True
            if not changed:
                break
    return out


def components(rgba: np.ndarray) -> list[tuple[int, int, int, int]]:
    height, width, _ = rgba.shape
    opaque = rgba[:, :, 3] > 0
    visited = np.zeros((height, width), dtype=np.uint8)
    found = []
    for y in range(height):
        for x in range(width):
            if not opaque[y, x] or visited[y, x]:
                continue
            stack = [(x, y)]
            visited[y, x] = 1
            minx = maxx = x
            miny = maxy = y
            count = 0
            while stack:
                cx, cy = stack.pop()
                count += 1
                minx = min(minx, cx)
                maxx = max(maxx, cx)
                miny = min(miny, cy)
                maxy = max(maxy, cy)
                for nx, ny in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)):
                    if 0 <= nx < width and 0 <= ny < height and opaque[ny, nx] and not visited[ny, nx]:
                        visited[ny, nx] = 1
                        stack.append((nx, ny))
            if count >= 80:
                found.append((miny, minx, maxx, maxy))
    return found


def main() -> None:
    source = Image.open(SOURCE).convert("RGB")
    rgba = cut_background(np.array(source))
    sheet = Image.fromarray(rgba, "RGBA")
    height, width, _ = rgba.shape
    rows = [[] for _ in CLASSES]
    for miny, minx, maxx, maxy in components(rgba):
        cy = (miny + maxy) // 2
        for index, (top, bottom) in enumerate(BANDS):
            if top - 8 <= cy <= bottom + 8:
                rows[index].append((miny, minx, maxx, maxy))
                break
    OUT.mkdir(parents=True, exist_ok=True)
    for name, frames in zip(CLASSES, rows):
        frames = sorted(frames, key=lambda item: item[1])
        if len(frames) != 8:
            raise SystemExit("%s has %d frames" % (name, len(frames)))
        crops = []
        for miny, minx, maxx, maxy in frames:
            pad = 2
            crop = sheet.crop((
                max(0, minx - pad),
                max(0, miny - pad),
                min(width, maxx + pad + 1),
                min(height, maxy + pad + 1),
            ))
            crops.append(Image.fromarray(peel_outline(np.array(crop.convert("RGBA")), name), "RGBA"))
        crops = scale_to_walk(crops, name)
        cell_w = crops[0].size[0]
        strip = Image.new("RGBA", (cell_w * len(crops), CELL_H), (0, 0, 0, 0))
        for index, crop in enumerate(crops):
            strip.paste(crop, (index * cell_w, 0), crop)
        strip = Image.fromarray(clear_scaled_outline(np.array(strip.convert("RGBA")), name), "RGBA")
        strip.save(OUT / ("%s.png" % name))
        print(name, strip.size)


if __name__ == "__main__":
    main()
