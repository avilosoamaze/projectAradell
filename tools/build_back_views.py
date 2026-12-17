#!/usr/bin/env python3
"""Back views for the four field sprites.

Pressing up on the wasteland map shows these sheets. Each sheet is three
frames, the same width and height as that class's front plate, so the feet
stay on the same pixel. Frame 0 is the stand. Frames 1 and 2 are the plate's
own steps, turned with it.

The pixels come from the front plate. The frame is mirrored, which is the
turn, then the face and the front of the costume are repainted with hair and
cloth taken from that same frame.
"""

from pathlib import Path

from PIL import Image, ImageOps

ROOT = Path(__file__).resolve().parents[1]
SPRITES = ROOT / "art" / "sprites"
OUT = SPRITES / "back"
CLASSES = ("fire_mage", "witch", "illusionist", "thief")

# Boxes are on the unmirrored plate. They are flipped with the frame.
FACE = {
    "fire_mage": (14, 16, 42, 44),
    "witch": (12, 30, 46, 52),
    "illusionist": (12, 24, 54, 50),
    "thief": (8, 28, 50, 46),
}
HAIR = {
    "fire_mage": (14, 1, 40, 16),
    "witch": (2, 26, 16, 48),
    "illusionist": (16, 4, 48, 22),
    "thief": (8, 10, 36, 22),
}


def is_outline(pixels, x, y, width, height):
    color = pixels[x, y]
    if color[3] < 40:
        return False
    for nx, ny in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
        if nx < 0 or ny < 0 or nx >= width or ny >= height or pixels[nx, ny][3] < 40:
            return True
    red, green, blue, _alpha = color
    return max(red, green, blue) < 28


def mirror_box(box, width):
    x0, y0, x1, y1 = box
    return (width - 1 - x1, y0, width - 1 - x0, y1)


def solid(color):
    return color is not None and color[3] > 170


def sample_box(pixels, box):
    x0, y0, x1, y1 = box
    rows = []
    for y in range(y0, y1 + 1):
        rows.append([pixels[x, y] for x in range(x0, x1 + 1)])
    return rows


def nearest_solid(rows, sx, sy):
    height = len(rows)
    width = len(rows[0]) if rows else 0
    sx = min(width - 1, max(0, sx))
    sy = min(height - 1, max(0, sy))
    if solid(rows[sy][sx]) and max(rows[sy][sx][:3]) > 28:
        return rows[sy][sx]
    for radius in range(1, 8):
        for dy in range(-radius, radius + 1):
            for dx in range(-radius, radius + 1):
                if max(abs(dx), abs(dy)) != radius:
                    continue
                y = sy + dy
                x = sx + dx
                if y < 0 or x < 0 or y >= height or x >= width:
                    continue
                color = rows[y][x]
                if solid(color) and max(color[:3]) > 28:
                    return color
    return None


def fill_from(image, dest, source, keep):
    pixels = image.load()
    width, height = image.size
    rows = sample_box(pixels, source)
    if not rows or not rows[0]:
        return
    dx0, dy0, dx1, dy1 = dest
    sh = len(rows)
    sw = len(rows[0])
    dw = max(1, dx1 - dx0)
    dh = max(1, dy1 - dy0)
    for y in range(max(0, dy0), min(height - 1, dy1) + 1):
        for x in range(max(0, dx0), min(width - 1, dx1) + 1):
            color = pixels[x, y]
            if color[3] < 40 or is_outline(pixels, x, y, width, height) or keep(color):
                continue
            sy = (y - dy0) * sh // dh
            sx = (x - dx0) * sw // dw
            picked = nearest_solid(rows, sx, sy)
            if picked is not None:
                pixels[x, y] = picked


def row_span(pixels, y, width):
    xs = [x for x in range(width) if pixels[x, y][3] > 40]
    if not xs:
        return None
    return xs[0], xs[-1]


def cloth_from_row(pixels, x, y, width, height, predicate):
    span = row_span(pixels, y, width)
    if span is not None:
        left, right = span
        for step in range(1, width):
            for nx in (x - step, x + step):
                if nx < left or nx > right:
                    continue
                color = pixels[nx, y]
                if color[3] > 170 and predicate(color) and not is_outline(pixels, nx, y, width, height):
                    return color
    for radius in range(1, 16):
        for dy in range(-radius, radius + 1):
            for dx in range(-radius, radius + 1):
                nx, ny = x + dx, y + dy
                if nx < 0 or ny < 0 or nx >= width or ny >= height:
                    continue
                color = pixels[nx, ny]
                if color[3] > 170 and predicate(color) and not is_outline(pixels, nx, ny, width, height):
                    return color
    return None


def recolor_center(image, y0, y1, select, predicate, fraction):
    pixels = image.load()
    width, height = image.size
    for y in range(max(0, y0), min(height, y1)):
        span = row_span(pixels, y, width)
        if span is None:
            continue
        left, right = span
        mid = (left + right) / 2.0
        limit = (right - left) * fraction
        for x in range(left + 1, right):
            color = pixels[x, y]
            if color[3] < 40 or is_outline(pixels, x, y, width, height):
                continue
            if abs(x - mid) > limit or not select(color):
                continue
            picked = cloth_from_row(pixels, x, y, width, height, predicate)
            if picked is not None:
                pixels[x, y] = picked


def is_flame(color):
    red, green, blue, alpha = color
    if alpha < 170 or red < 200:
        return False
    if green > 180 and (red - green) < 45 and blue < 160:
        return True
    return blue < 70 and (red - blue) > 140 and green > 50


def is_gold(color):
    red, green, blue, alpha = color
    return alpha > 170 and red > 165 and green > 115 and blue < 120 and (red - blue) > 45 and green > blue + 15


def is_mage_outer(color):
    red, green, blue, alpha = color
    if alpha < 170 or is_gold(color) or is_flame(color):
        return False
    return 55 < red < 175 and 15 < green < 95 and 25 < blue < 115 and red + 10 > blue and blue + 12 > green


def is_mage_inner(color):
    red, green, blue, alpha = color
    if alpha < 170 or is_gold(color) or is_flame(color) or is_mage_outer(color):
        return False
    return red > 95 and 40 < green < 150 and blue < 110 and red > blue + 25


def is_hat(color):
    red, green, blue, alpha = color
    if alpha < 170:
        return False
    return blue > 70 and blue + 8 > red and red < 140 and green < 120 and green < blue + 20


def is_green(color):
    red, green, blue, alpha = color
    return alpha > 170 and green > 80 and green > red + 12 and green > blue + 8


def is_white(color):
    red, green, blue, alpha = color
    return alpha > 170 and red > 200 and green > 195 and blue > 175


def is_witch_robe(color):
    red, green, blue, alpha = color
    if alpha < 170 or is_white(color) or is_green(color):
        return False
    return 35 < red < 150 and 25 < green < 120 and 55 < blue < 180 and blue + 5 > red


def is_ear(color):
    red, green, blue, alpha = color
    return (
        alpha > 180
        and red > 185
        and 110 < green < 185
        and 110 < blue < 185
        and red > green + 25
        and red > blue + 25
        and abs(green - blue) < 45
    )


def is_cape(color):
    red, green, blue, alpha = color
    if alpha < 170 or (green > 180 and blue > 180 and red < 170):
        return False
    return red > 185 and green > 175 and blue > 160 and abs(red - green) < 30


def is_tunic(color):
    red, green, blue, alpha = color
    if alpha < 170 or is_cape(color):
        return False
    if green > 180 and blue > 180 and red < 170:
        return False
    return blue > 80 and blue > red + 15 and red < 140 and green < blue + 20


def is_cyan(color):
    red, green, blue, alpha = color
    return alpha > 140 and green > 175 and blue > 185 and red < 170


def is_skin(color):
    red, green, blue, alpha = color
    if alpha < 170 or red < 160 or green < 90 or blue > 200:
        return False
    return red + 15 >= green and (red - blue) > 25 and not is_flame(color)


def is_blue_cloth(color):
    red, green, blue, alpha = color
    return alpha > 170 and blue > 90 and blue > red + 20 and blue > green


def paint_mage(image):
    width = image.size[0]
    fill_from(
        image,
        mirror_box(FACE["fire_mage"], width),
        mirror_box(HAIR["fire_mage"], width),
        lambda color: is_flame(color),
    )
    recolor_center(image, 40, 90, lambda color: is_mage_inner(color) or is_gold(color), is_mage_outer, 0.34)


def paint_witch(image):
    pixels = image.load()
    width, height = image.size
    fill_from(
        image,
        mirror_box(FACE["witch"], width),
        mirror_box(HAIR["witch"], width),
        lambda color: is_green(color),
    )
    for y in range(12, 28):
        for x in range(width):
            color = pixels[x, y]
            if color[3] < 170:
                continue
            red, green, blue, _alpha = color
            light = red > 170 and green > 120 and blue > 110 and red + green + blue > 460
            if not (is_ear(color) or light):
                continue
            if is_hat(color) or is_green(color):
                continue
            picked = cloth_from_row(pixels, x, y, width, height, is_hat)
            if picked is not None:
                pixels[x, y] = picked
    recolor_center(image, 46, 78, is_white, is_witch_robe, 0.36)
    # Hair falling down the back, under the brim and above the sash.
    hair = sample_box(pixels, mirror_box(HAIR["witch"], width))
    for y in range(int(height * 0.50), int(height * 0.62)):
        span = row_span(pixels, y, width)
        if span is None:
            continue
        left, right = span
        mid = (left + right) // 2
        for x in range(mid - 5, mid + 6):
            color = pixels[x, y]
            if color[3] < 40 or is_outline(pixels, x, y, width, height):
                continue
            if is_green(color) or is_white(color) or is_hat(color):
                continue
            picked = nearest_solid(hair, x - (mid - 5), (y - int(height * 0.50)) % max(1, len(hair)))
            if picked is not None:
                pixels[x, y] = picked


def paint_illusionist(image):
    width, height = image.size
    fill_from(
        image,
        mirror_box(FACE["illusionist"], width),
        mirror_box(HAIR["illusionist"], width),
        lambda color: is_cyan(color),
    )
    recolor_center(
        image,
        48,
        86,
        lambda color: is_tunic(color) or is_gold(color) or is_skin(color),
        is_cape,
        0.55,
    )
    # Hands sit in front on the plate. From behind the cape covers them.
    pixels = image.load()
    for y in range(50, height - 8):
        for x in range(width):
            color = pixels[x, y]
            if not is_skin(color) or is_outline(pixels, x, y, width, height):
                continue
            picked = cloth_from_row(pixels, x, y, width, height, is_cape)
            if picked is not None:
                pixels[x, y] = picked


def paint_thief(image):
    width = image.size[0]
    fill_from(
        image,
        mirror_box(FACE["thief"], width),
        mirror_box(HAIR["thief"], width),
        lambda color: is_green(color),
    )


PAINT = {
    "fire_mage": paint_mage,
    "witch": paint_witch,
    "illusionist": paint_illusionist,
    "thief": paint_thief,
}


def load_frames(class_id):
    image = Image.open(SPRITES / f"{class_id}.png").convert("RGBA")
    frame_w = image.size[0] // 3
    height = image.size[1]
    return [image.crop((index * frame_w, 0, (index + 1) * frame_w, height)) for index in range(3)]


def turn_frame(frame, class_id):
    turned = ImageOps.mirror(frame)
    PAINT[class_id](turned)
    return turned


def build(class_id):
    frames = load_frames(class_id)
    turned = [turn_frame(frame, class_id) for frame in frames]
    frame_w, height = frames[0].size
    sheet = Image.new("RGBA", (frame_w * 3, height), (0, 0, 0, 0))
    for index, frame in enumerate(turned):
        if frame.size != (frame_w, height):
            raise SystemExit(f"{class_id} back frame {index} is {frame.size}")
        sheet.paste(frame, (index * frame_w, 0))
    return sheet


def preview():
    scale = 4
    tiles = []
    for class_id in CLASSES:
        front = Image.open(SPRITES / f"{class_id}.png").convert("RGBA")
        back = Image.open(OUT / f"{class_id}.png").convert("RGBA")
        frame_w = front.size[0] // 3
        tiles.append((
            front.crop((0, 0, frame_w, front.size[1])),
            back.crop((0, 0, frame_w, back.size[1])),
        ))
    width = max(front.size[0] for front, _back in tiles) * scale
    height = sum(front.size[1] for front, _back in tiles) * scale + 12 * len(tiles)
    image = Image.new("RGBA", (width * 2 + 24, height), (48, 42, 40, 255))
    y = 8
    for front, back in tiles:
        image.alpha_composite(front.resize((front.size[0] * scale, front.size[1] * scale), Image.Resampling.NEAREST), (8, y))
        image.alpha_composite(back.resize((back.size[0] * scale, back.size[1] * scale), Image.Resampling.NEAREST), (width + 16, y))
        y += front.size[1] * scale + 12
    image.save("/tmp/aradell-backs.png")


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for class_id in CLASSES:
        sheet = build(class_id)
        sheet.save(OUT / f"{class_id}.png")
        print(class_id, sheet.size)
    preview()


if __name__ == "__main__":
    main()
