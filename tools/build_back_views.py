#!/usr/bin/env python3
"""Back views and class gaits for the four field sprites.

Up, up-left, and up-right play art/sprites/back/{class}.png. Left and right
keep the front sheet. Each sheet is three frames of the same size as the
class plate. Frame 0 of the front sheet is the plate, unchanged. Frames 1 and
2 are that class's gait. The back sheet uses the same gait on a turned figure,
so the head, cloak, and legs all read as the back.
"""

from pathlib import Path

from PIL import Image, ImageOps

ROOT = Path(__file__).resolve().parents[1]
SPRITES = ROOT / "art" / "sprites"
OUT = SPRITES / "back"
CLASSES = ("fire_mage", "witch", "illusionist", "thief")


def is_edge(pixels, x, y, width, height):
    color = pixels[x, y]
    if color[3] < 40:
        return False
    for nx, ny in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
        if nx < 0 or ny < 0 or nx >= width or ny >= height or pixels[nx, ny][3] < 40:
            return True
    red, green, blue, _alpha = color
    return max(red, green, blue) < 32


def row_span(pixels, y, width):
    xs = [x for x in range(width) if pixels[x, y][3] > 40]
    if not xs:
        return None
    return xs[0], xs[-1]


def collect(pixels, box, predicate):
    x0, y0, x1, y1 = box
    found = []
    width = x1 - x0
    height = y1 - y0
    for y in range(y0, y1):
        for x in range(x0, x1):
            color = pixels[x, y]
            if color[3] < 200 or max(color[:3]) < 36:
                continue
            if is_edge(pixels, x, y, width + x0, height + y0):
                continue
            if predicate(color):
                found.append(color)
    if not found:
        raise SystemExit(f"empty palette {box}")
    found.sort(key=lambda color: color[0] + color[1] + color[2])
    return found


def pick(palette, x, y, bias):
    # Smooth shade only. Speckle in the hair was reading as eyes.
    bias = min(1.0, max(0.0, bias))
    index = int(round(bias * (len(palette) - 1)))
    return palette[index]


def darken(color, amount):
    return tuple(max(0, channel - amount) for channel in color[:3]) + (color[3],)


def is_flame(color):
    red, green, blue, alpha = color
    if alpha < 180 or red < 220:
        return False
    if blue < 55 and green > 50:
        return True
    return green > 200 and (red - green) < 40 and blue < 155


def is_skin(color):
    red, green, blue, alpha = color
    return (
        alpha > 180
        and red > 165
        and green > 105
        and blue < 175
        and (red - blue) > 28
        and red + 20 >= green
        and not is_flame(color)
    )


def is_maroon(color):
    red, green, blue, alpha = color
    return alpha > 180 and 45 < red < 155 and green < 85 and 18 < blue < 95 and red > green and red < 160


def is_blonde(color):
    red, green, blue, alpha = color
    return alpha > 180 and red > 120 and green > 85 and blue < 170 and red > blue + 18 and green + 25 > blue


def is_purple(color):
    red, green, blue, alpha = color
    return alpha > 180 and blue > 55 and blue + 8 >= red and red < 145 and green < 115 and not is_blonde(color)


def is_green(color):
    red, green, blue, alpha = color
    return alpha > 180 and green > 75 and green > red + 8 and green > blue + 8


def is_white(color):
    red, green, blue, alpha = color
    return alpha > 180 and red > 200 and green > 190 and blue > 170


def is_cape(color):
    red, green, blue, alpha = color
    if alpha < 180 or (green > 185 and blue > 185 and red < 165):
        return False
    return red > 185 and green > 175 and blue > 155 and abs(red - green) < 36


def is_cyan(color):
    red, green, blue, alpha = color
    return alpha > 120 and green > 170 and blue > 180 and red < 170


def is_brown(color):
    red, green, blue, alpha = color
    return alpha > 180 and 55 < red < 200 and 28 < green < 155 and blue < 120 and red > green and red > blue + 12


def is_blue(color):
    red, green, blue, alpha = color
    return alpha > 180 and blue > 90 and blue > red + 18 and blue > green


def is_olive(color):
    red, green, blue, alpha = color
    return alpha > 180 and 65 < red < 175 and 55 < green < 165 and 18 < blue < 95 and abs(red - green) < 55 and green + 15 > blue


def is_gold(color):
    red, green, blue, alpha = color
    return alpha > 180 and red > 160 and green > 110 and blue < 120 and (red - blue) > 40


def load_frames(class_id):
    image = Image.open(SPRITES / f"{class_id}.png").convert("RGBA")
    frame_w = image.size[0] // 3
    height = image.size[1]
    return [image.crop((index * frame_w, 0, (index + 1) * frame_w, height)) for index in range(3)], frame_w, height


def class_palettes(class_id, stand):
    pixels = stand.load()
    width, height = stand.size

    def box(rect, pred):
        x0, y0, x1, y1 = rect
        return collect(pixels, (x0, y0, min(width - 1, x1), min(height - 1, y1)), pred)

    if class_id == "fire_mage":
        return {
            "hair": box((14, 1, 40, 16), lambda c: max(c[:3]) < 140 and abs(c[0] - c[1]) < 24 and abs(c[1] - c[2]) < 24),
            "cloth": box((8, 62, 20, 84), is_maroon),
        }
    if class_id == "witch":
        return {
            "hair": box((1, 26, 16, 50), is_blonde),
            "cloth": box((18, 58, 36, 80), is_purple),
            "hat": box((18, 4, 40, 24), is_purple),
        }
    if class_id == "illusionist":
        return {
            "hair": box((16, 6, 48, 24), is_brown),
            "cloth": box((2, 56, 18, 80), is_cape),
        }
    return {
        "hair": box((8, 12, 32, 22), is_brown),
        "cloth": box((6, 48, 22, 70), is_olive),
    }


def in_center(x, span, fraction):
    left, right = span
    mid = (left + right) / 2
    return abs(x - mid) <= (right - left) * fraction * 0.5


def paint_back(stand, class_id):
    pals = class_palettes(class_id, stand)
    turned = ImageOps.mirror(stand)
    pixels = turned.load()
    width, height = turned.size
    for y in range(height):
        span = row_span(pixels, y, width)
        if span is None:
            continue
        left, right = span
        mid = (left + right) / 2
        for x in range(width):
            color = pixels[x, y]
            if color[3] < 40 or is_edge(pixels, x, y, width, height):
                continue
            if is_cyan(color):
                continue
            # The flame sits in the raised hand, off to the side. Skin is not flame.
            if class_id == "fire_mage" and is_flame(color) and x > mid:
                continue
            painted = None
            if class_id == "fire_mage":
                hand = is_skin(color) and x > mid and not in_center(x, span, 0.5)
                if y < 44 and not hand:
                    bias = 1 - min(1, abs(x - mid) / max(1, (right - left) / 2))
                    painted = pick(pals["hair"], x, y, bias)
                    if abs(x - mid) <= 1:
                        painted = darken(painted, 22)
                elif 44 <= y < 88 and in_center(x, span, 0.8) and not hand:
                    if is_gold(color) and (abs(x - left) < 4 or abs(right - x) < 4):
                        continue
                    bias = 0.35 + 0.5 * (1 - min(1, abs(x - mid) / max(1, (right - left) / 2)))
                    painted = pick(pals["cloth"], x, y, bias)
                    if abs(x - mid) <= 1:
                        painted = darken(painted, 22)
            elif class_id == "witch":
                # The hat stays. Only the pink inner ear, which faces the front, becomes hat cloth.
                if y < 28:
                    if is_white(color) or is_skin(color) or (color[0] > 180 and color[2] > 130 and color[0] > color[1] + 20):
                        painted = pick(pals["hat"], x, y, 0.6)
                elif y < 42 and not is_green(color):
                    bias = 1 - min(1, abs(x - mid) / max(1, (right - left) / 2))
                    painted = pick(pals["hair"], x, y, 0.35 + 0.6 * bias)
                elif y < 56 and abs(x - mid) <= 4 and not is_green(color) and not is_white(color):
                    painted = pick(pals["hair"], x, y, 0.4)
                elif y >= 42 and not is_green(color):
                    if is_white(color) and y >= 78:
                        continue
                    if y > 88 and is_brown(color):
                        continue
                    bias = 0.35 + 0.4 * min(1, (y - 44) / 40)
                    painted = pick(pals["cloth"], x, y, bias)
                    if abs(x - mid) <= 1 and y < 78:
                        painted = darken(painted, 16)
            elif class_id == "illusionist":
                if y < 50:
                    bias = 1 - min(1, abs(x - mid) / max(1, (right - left) / 2))
                    painted = pick(pals["hair"], x, y, bias)
                    if abs(x - mid) <= 1:
                        painted = darken(painted, 22)
                elif y < 84:
                    if is_brown(color) and y > 78:
                        continue
                    bias = 0.62 if in_center(x, span, 0.45) else 0.85
                    painted = pick(pals["cloth"], x, y, bias)
                    if abs(x - mid) <= 1:
                        painted = darken(painted, 14)
            else:
                if 16 <= y < 30 and is_blue(color):
                    continue
                if y < 46 and not is_green(color):
                    bias = 1 - min(1, abs(x - mid) / max(1, (right - left) / 2))
                    painted = pick(pals["hair"], x, y, bias)
                    if abs(x - mid) <= 1 and y > 28:
                        painted = darken(painted, 20)
                elif 46 <= y < 78 and not is_green(color) and not is_white(color) and in_center(x, span, 0.72):
                    painted = pick(pals["cloth"], x, y, 0.5)
                    if abs(x - mid) <= 1:
                        painted = darken(painted, 14)
            if painted is not None:
                pixels[x, y] = painted
    return turned


def shift_image(src, dx_at):
    """dx_at(x, y) -> horizontal shift. Feet stay on their original rows."""
    width, height = src.size
    out = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    source = src.load()
    dest = out.load()
    for y in range(height):
        for x in range(width):
            color = source[x, y]
            if color[3] < 10:
                continue
            nx = x + dx_at(x, y)
            if 0 <= nx < width:
                dest[nx, y] = color
    return out


def gait_shift(class_id, phase):
    """Each row moves together, so the figure does not tear.

    Fire mage: shoulders and hair one way, the robe hem the other.
    Witch: the hat lags, then the cloak swings, then the hem comes back.
    Illusionist: the head leads and the cape swings against it.
    Thief: the whole turned body, head included, leans into the stride.
    """

    def mage(x, y):
        if y < 58:
            return phase * 1
        return phase * -2

    def witch(x, y):
        if y < 30:
            return phase * -1
        if y < 78:
            return phase * 2
        return phase * -2

    def illusionist(x, y):
        if y < 48:
            return phase * 2
        return phase * -1

    def thief(x, y):
        return phase * 3

    return {"fire_mage": mage, "witch": witch, "illusionist": illusionist, "thief": thief}[class_id]


def sheet_from(frames):
    frame_w, height = frames[0].size
    image = Image.new("RGBA", (frame_w * 3, height), (0, 0, 0, 0))
    for index, frame in enumerate(frames):
        if frame.size != (frame_w, height):
            raise SystemExit(f"frame {index} is {frame.size}")
        image.paste(frame, (index * frame_w, 0))
    return image


def build_class(class_id):
    frames, frame_w, height = load_frames(class_id)
    stand = frames[0]
    back_stand = paint_back(stand, class_id)
    if back_stand.size != stand.size:
        raise SystemExit(f"{class_id} back size {back_stand.size}")
    shift = gait_shift(class_id, 1)
    front_steps = [shift_image(stand, shift), shift_image(stand, gait_shift(class_id, -1))]
    back_steps = [shift_image(back_stand, shift), shift_image(back_stand, gait_shift(class_id, -1))]
    front = sheet_from([stand, *front_steps])
    back = sheet_from([back_stand, *back_steps])
    # The plate itself is frame 0. The gait only replaces the two steps.
    original = Image.open(SPRITES / f"{class_id}.png").convert("RGBA")
    if front.crop((0, 0, frame_w, height)).tobytes() != original.crop((0, 0, frame_w, height)).tobytes():
        raise SystemExit(f"{class_id} stand drifted off the plate")
    if front_steps[0].tobytes() == front_steps[1].tobytes():
        raise SystemExit(f"{class_id} front gait frames match")
    if back_steps[0].tobytes() == back_stand.tobytes():
        raise SystemExit(f"{class_id} back gait did not move")
    return front, back


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for class_id in CLASSES:
        front, back = build_class(class_id)
        front.save(SPRITES / f"{class_id}.png")
        back.save(OUT / f"{class_id}.png")
        print(class_id, "front", front.size, "back", back.size)


if __name__ == "__main__":
    main()
