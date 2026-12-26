#!/usr/bin/env python3
"""Cut the battle idle sheet into one transparent strip per class.

The source sheet has six rows, top to bottom: Fire Mage, Illusionist, Witch,
Thief, Sorceress, Voidling. Each row has four left-facing frames, then four
right-facing frames. The white field is removed. The caped boy's white cape
stays, because the flood fill stops at the outline.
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
            crops.append(sheet.crop((
                max(0, minx - pad),
                max(0, miny - pad),
                min(width, maxx + pad + 1),
                min(height, maxy + pad + 1),
            )))
        cell_w = max(crop.size[0] for crop in crops)
        cell_h = max(crop.size[1] for crop in crops)
        strip = Image.new("RGBA", (cell_w * len(crops), cell_h), (0, 0, 0, 0))
        for index, crop in enumerate(crops):
            strip.paste(crop, (index * cell_w + (cell_w - crop.size[0]) // 2, cell_h - crop.size[1]), crop)
        strip.save(OUT / ("%s.png" % name))
        print(name, strip.size)


if __name__ == "__main__":
    main()
