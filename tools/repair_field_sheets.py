#!/usr/bin/env python3
"""Clean the four field walks and redraw each back from that costume.

Frame 0 of every front sheet stays the class plate. Frames 1 and 2 are the
same stand with only the feet stepping, so the robe, cape, and knife are not
torn open. The rear sheets are the mirrored costume with the face and the
front opening closed, which is the back of that outfit. They are not the old
art/sprites/back sheets, and this script never reads or writes those files.
"""

from pathlib import Path

from PIL import Image, ImageOps

ROOT = Path(__file__).resolve().parents[1]
SPRITES = ROOT / "art" / "sprites"
REAR = SPRITES / "rear"
CLASSES = ("fire_mage", "witch", "illusionist", "thief")


def touches_outside(pixels, x, y, width, height):
    if pixels[x, y][3] < 40:
        return False
    for nx, ny in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
        if nx < 0 or ny < 0 or nx >= width or ny >= height or pixels[nx, ny][3] < 40:
            return True
    return False


def spans(pixels, y, width):
    groups = []
    for x in range(width):
        if pixels[x, y][3] <= 40:
            continue
        if groups and x == groups[-1][-1] + 1:
            groups[-1].append(x)
        else:
            groups.append([x])
    return [(group[0], group[-1], len(group)) for group in groups]


def row_span(pixels, y, width):
    found = spans(pixels, y, width)
    if not found:
        return None
    return found[0][0], found[-1][1]


def in_center(x, span, fraction):
    left, right = span
    mid = (left + right) / 2.0
    return abs(x - mid) <= (right - left) * fraction * 0.5


def nearest(pixels, x, y, width, height, predicate, radius=16):
    best = None
    best_d = radius * radius + 1
    for dy in range(-radius, radius + 1):
        yy = y + dy
        if yy < 0 or yy >= height:
            continue
        for dx in range(-radius, radius + 1):
            dist = dx * dx + dy * dy
            if dist >= best_d:
                continue
            xx = x + dx
            if xx < 0 or xx >= width:
                continue
            color = pixels[xx, yy]
            if color[3] > 200 and predicate(color):
                best = color
                best_d = dist
    return best


def darken(color, amount):
    return tuple(max(0, channel - amount) for channel in color[:3]) + (color[3],)


def is_skin(color):
    red, green, blue, alpha = color
    return alpha > 180 and red > 170 and green > 110 and blue < 180 and red > blue + 25


def is_flame(color):
    red, green, blue, alpha = color
    if alpha < 180 or red < 220:
        return False
    if blue < 50 and green > 40:
        return True
    return green > 200 and (red - green) < 35 and blue < 140


def is_gold(color):
    red, green, blue, alpha = color
    return alpha > 180 and red > 140 and 90 < green < 190 and blue < 120 and red > blue + 40 and green > blue + 15


def is_maroon(color):
    red, green, blue, alpha = color
    return alpha > 180 and 50 < red < 160 and green < 90 and 20 < blue < 100 and red > green + 10


def is_grey_hair(color):
    red, green, blue, alpha = color
    return alpha > 180 and 40 < red < 130 and abs(red - green) < 16 and abs(green - blue) < 16


def is_blonde(color):
    red, green, blue, alpha = color
    return alpha > 180 and red > 150 and green > 110 and blue < 160 and red > blue + 20 and green + 30 > blue and red < 245


def is_purple(color):
    red, green, blue, alpha = color
    return alpha > 180 and blue > 60 and blue + 15 >= red and red < 150 and green < 130 and not is_blonde(color)


def is_green(color):
    red, green, blue, alpha = color
    return alpha > 180 and green > 70 and green > red + 8 and green > blue


def is_white(color):
    red, green, blue, alpha = color
    return alpha > 180 and red > 200 and green > 185 and blue > 160


def is_brown(color):
    red, green, blue, alpha = color
    return alpha > 180 and 50 < red < 210 and 30 < green < 160 and blue < 120 and red > green and red > blue + 12


def is_cyan(color):
    red, green, blue, alpha = color
    return alpha > 80 and green > 180 and blue > 190 and red < 180


def is_cape(color):
    red, green, blue, alpha = color
    return alpha > 180 and red > 210 and green > 200 and blue > 180 and not is_cyan(color)


def is_blue(color):
    red, green, blue, alpha = color
    return alpha > 180 and blue > 90 and blue > red + 20 and blue > green


def is_olive(color):
    red, green, blue, alpha = color
    return alpha > 180 and 70 < red < 190 and 60 < green < 170 and blue < 100 and abs(red - green) < 50 and green > blue + 10


# Colors measured from the front plates. The fill does not sample the face,
# so skin cannot be copied back in as if it were hair.
HAIR = {
    "fire_mage": ((48, 46, 48, 255), (72, 70, 71, 255), (96, 94, 95, 255)),
    "witch": ((150, 108, 70, 255), (186, 137, 108, 255), (214, 168, 120, 255)),
    "illusionist": ((86, 54, 32, 255), (129, 86, 49, 255), (164, 112, 64, 255)),
    "thief": ((90, 58, 34, 255), (120, 78, 46, 255), (156, 104, 60, 255)),
}
CLOTH = {
    "fire_mage": ((67, 29, 38, 255), (103, 43, 57, 255), (132, 62, 74, 255)),
    "witch": ((58, 50, 70, 255), (83, 72, 94, 255), (112, 98, 124, 255)),
    "illusionist": ((214, 206, 184, 255), (242, 236, 214, 255), (254, 252, 237, 255)),
    "thief": ((96, 86, 40, 255), (133, 122, 62, 255), (164, 150, 82, 255)),
}
HAT = ((58, 50, 70, 255), (83, 72, 94, 255), (112, 98, 124, 255))


def shade_from(palette, x, mid, span, part):
    left, right = span
    half = max(1, (right - left) / 2)
    side = min(1.0, abs(x - mid) / half)
    # A one-pixel part belongs on the hair. The cloth stays a solid back panel.
    if part and abs(x - mid) <= 0:
        return palette[0]
    return palette[2] if side < 0.45 else palette[1]


def cover_back(stand, class_id):
    """The same costume, seen from behind.

    Outline, hem, hat, flame, cape edge, bow, and knife stay. The face and the
    front of the clothes are replaced with that character's hair and outer cloth.
    """
    turned = ImageOps.mirror(stand)
    source = turned.load()
    out = turned.copy()
    pixels = out.load()
    width, height = turned.size
    hair = HAIR[class_id]
    cloth = CLOTH[class_id]

    def fill(x, y, palette, part=False):
        span = row_span(source, y, width)
        if span is None:
            return
        pixels[x, y] = shade_from(palette, x, (span[0] + span[1]) / 2.0, span, part)

    for y in range(height):
        span = row_span(source, y, width)
        if span is None:
            continue
        left, right = span
        for x in range(width):
            color = source[x, y]
            if color[3] < 40 or touches_outside(source, x, y, width, height):
                continue
            if is_flame(color) or is_cyan(color):
                continue
            edge = min(x - left, right - x) <= 2
            if class_id == "fire_mage":
                if is_skin(color) and not in_center(x, span, 0.5):
                    continue
                if y < 44:
                    fill(x, y, hair, True)
                elif y < 88 and not edge and not (is_gold(color) and not in_center(x, span, 0.5)):
                    fill(x, y, cloth)
            elif class_id == "witch":
                if is_green(color):
                    continue
                if is_white(color) and y >= 76:
                    continue
                if y < 28 and (is_skin(color) or is_white(color) or color[0] > 180):
                    fill(x, y, HAT)
                elif 28 <= y < 52 and in_center(x, span, 0.86):
                    fill(x, y, hair, True)
                elif 52 <= y < 62 and abs(x - (left + right) / 2) <= 4:
                    fill(x, y, hair, True)
                elif 44 <= y < 80 and in_center(x, span, 0.7):
                    fill(x, y, cloth)
            elif class_id == "illusionist":
                if y < 50 and in_center(x, span, 0.92):
                    fill(x, y, hair, True)
                elif 50 <= y < 84 and not edge and not (is_brown(color) and y > 78):
                    fill(x, y, cloth)
            else:
                if is_green(color):
                    continue
                if is_blue(color) and 18 <= y < 30:
                    continue
                if 16 <= y < 44 and in_center(x, span, 0.84):
                    fill(x, y, hair, True)
                elif 40 <= y < 74 and in_center(x, span, 0.55) and (is_skin(color) or is_white(color) or is_gold(color)):
                    fill(x, y, cloth)
    if class_id == "thief":
        for y in range(27, 38):
            center = int(mid_of(pixels, y, width))
            for x in range(center - 1, center + 2):
                if 0 <= x < width and pixels[x, y][3] > 40 and not touches_outside(pixels, x, y, width, height):
                    pixels[x, y] = (32, 58, 103, 255) if abs(x - center) == 0 else (55, 95, 163, 255)
    return out


def mid_of(pixels, y, width):
    span = row_span(pixels, y, width)
    if span is None:
        return width / 2
    return (span[0] + span[1]) / 2.0


def foot_rows(pixels, width, height):
    """Separated feet and legs. A solid robe row ends the walk region."""
    found = []
    for y in range(height - 1, max(0, height - 30), -1):
        big = [span for span in spans(pixels, y, width) if span[2] >= 5]
        if len(big) < 2:
            if found:
                break
            continue
        ordered = sorted(big)
        left, right = ordered[0], ordered[-1]
        if right[0] - left[1] < 2:
            if found:
                break
            continue
        found.append((y, left, right))
    return found


def step_frame(stand, phase):
    """Bend the feet. The shift fades out at the hip, so the costume does not tear."""
    frame = stand.copy()
    source = stand.load()
    dest = frame.load()
    width, height = stand.size
    rows = foot_rows(source, width, height)
    if len(rows) < 2:
        raise SystemExit(f"could not find two feet, phase {phase}")
    count = len(rows)
    shifts = []
    for index, (y, left, right) in enumerate(rows):
        # index 0 is the sole. The row nearest the hip does not move.
        amount = int(round(3 * (1 - index / max(1, count - 1))))
        shifts.append((y, left, right, amount * phase))
    for y, left, right, _dx in shifts:
        for start, end, _count in (left, right):
            for x in range(start, end + 1):
                dest[x, y] = (0, 0, 0, 0)
    for y, left, right, dx in shifts:
        if dx == 0:
            for start, end, _count in (left, right):
                for x in range(start, end + 1):
                    dest[x, y] = source[x, y]
            continue
        for span, sign in ((left, -1), (right, 1)):
            start, end, _count = span
            for x in range(start, end + 1):
                color = source[x, y]
                if color[3] < 40:
                    continue
                nx = x + sign * dx
                if 0 <= nx < width:
                    dest[nx, y] = color
    return frame


def sheet_from(frames):
    width, height = frames[0].size
    image = Image.new("RGBA", (width * 3, height), (0, 0, 0, 0))
    for index, frame in enumerate(frames):
        image.paste(frame, (index * width, 0))
    return image


def interior_tears(frame, y0, y1):
    pixels = frame.load()
    width, height = frame.size
    tears = 0
    for y in range(y0, min(y1, height)):
        row = spans(pixels, y, width)
        big = [span for span in row if span[2] >= 8]
        if len(big) < 1:
            continue
        body = (big[0][0], big[-1][1])
        for x in range(body[0] + 2, body[1] - 1):
            if pixels[x, y][3] > 40:
                continue
            left = any(pixels[x - d, y][3] > 40 for d in range(1, 3))
            right = any(pixels[x + d, y][3] > 40 for d in range(1, 3))
            if left and right:
                tears += 1
    return tears


def build(class_id):
    image = Image.open(SPRITES / f"{class_id}.png").convert("RGBA")
    frame_w = image.size[0] // 3
    height = image.size[1]
    stand = image.crop((0, 0, frame_w, height))
    front_steps = [step_frame(stand, 1), step_frame(stand, -1)]
    back_stand = cover_back(stand, class_id)
    back_steps = [step_frame(back_stand, 1), step_frame(back_stand, -1)]
    if stand.tobytes() != image.crop((0, 0, frame_w, height)).tobytes():
        raise SystemExit(f"{class_id} plate changed")
    cut = min(row[0] for row in foot_rows(stand.load(), frame_w, height))
    for frame in front_steps:
        if frame.crop((0, 0, frame_w, cut)).tobytes() != stand.crop((0, 0, frame_w, cut)).tobytes():
            raise SystemExit(f"{class_id} front step changed the costume")
        if interior_tears(frame, 40, cut) > interior_tears(stand, 40, cut):
            raise SystemExit(f"{class_id} front step opened a gap")
    for frame in back_steps:
        if interior_tears(frame, 40, height) > interior_tears(back_stand, 40, height) + 4:
            raise SystemExit(f"{class_id} back step opened a gap")
    front = sheet_from([stand, *front_steps])
    # The plate itself must survive the save.
    if front.crop((0, 0, frame_w, height)).tobytes() != stand.tobytes():
        raise SystemExit(f"{class_id} stand drifted")
    return front, sheet_from([back_stand, *back_steps])


def main():
    REAR.mkdir(parents=True, exist_ok=True)
    for class_id in CLASSES:
        front, rear = build(class_id)
        front.save(SPRITES / f"{class_id}.png")
        rear.save(REAR / f"{class_id}.png")
        print(class_id, "front", front.size, "rear", rear.size)


if __name__ == "__main__":
    main()
