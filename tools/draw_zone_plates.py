#!/usr/bin/env python3
"""Draw the ice, jade forest, and city field plates. Does not touch the wasteland plate."""

from PIL import Image, ImageDraw

W, H = 1152, 864


def _noise(draw: ImageDraw.ImageDraw, colors: list[tuple[int, int, int]], seed: int) -> None:
	n = seed
	for y in range(0, H, 4):
		for x in range(0, W, 4):
			n = (n * 1103515245 + 12345) & 0x7FFFFFFF
			if n % 7 == 0:
				draw.rectangle((x, y, x + 3, y + 3), fill=colors[n % len(colors)])


def _path(draw: ImageDraw.ImageDraw, color: tuple[int, int, int], edge: tuple[int, int, int]) -> None:
	draw.rectangle((0, 390, W, 500), fill=color)
	draw.rectangle((0, 386, W, 392), fill=edge)
	draw.rectangle((0, 498, W, 504), fill=edge)


def frostfield() -> Image.Image:
	im = Image.new("RGB", (W, H), (168, 198, 214))
	draw = ImageDraw.Draw(im)
	_noise(draw, [(150, 184, 204), (186, 214, 226), (132, 168, 190)], 11)
	_path(draw, (214, 228, 236), (120, 156, 176))
	for i, (x, y) in enumerate(((80, 80), (300, 140), (540, 70), (820, 160), (1040, 90),
								(140, 620), (400, 700), (680, 640), (960, 720), (1100, 600))):
		draw.polygon([(x, y + 70), (x + 28, y), (x + 56, y + 70)], fill=(92, 140, 168))
		draw.polygon([(x + 10, y + 70), (x + 28, y + 18), (x + 46, y + 70)], fill=(210, 232, 240))
		draw.rectangle((x + 22, y + 70, x + 34, y + 86), fill=(70, 110, 136))
	for x, y in ((220, 240), (760, 280), (480, 760), (900, 560)):
		draw.ellipse((x, y, x + 70, y + 28), fill=(198, 222, 232))
	return im


def jade_forest() -> Image.Image:
	im = Image.new("RGB", (W, H), (28, 78, 52))
	draw = ImageDraw.Draw(im)
	_noise(draw, [(22, 64, 42), (36, 96, 60), (18, 52, 36)], 23)
	_path(draw, (92, 112, 64), (48, 72, 40))
	for x, y in ((60, 40), (240, 90), (460, 30), (700, 80), (940, 40), (1100, 120),
				 (40, 560), (260, 640), (500, 580), (760, 660), (1000, 600), (180, 760), (860, 780)):
		draw.rectangle((x + 22, y + 48, x + 36, y + 92), fill=(62, 42, 28))
		draw.ellipse((x, y, x + 64, y + 58), fill=(18, 110, 64))
		draw.ellipse((x + 10, y + 8, x + 50, y + 42), fill=(46, 148, 82))
	return im


def lantern_city() -> Image.Image:
	im = Image.new("RGB", (W, H), (62, 58, 64))
	draw = ImageDraw.Draw(im)
	_noise(draw, [(54, 50, 56), (72, 68, 74), (46, 44, 50)], 41)
	# Streets.
	draw.rectangle((0, 400, W, 490), fill=(96, 90, 86))
	draw.rectangle((520, 0, 620, H), fill=(96, 90, 86))
	for y in range(40, H, 160):
		for x in range(40, W, 180):
			if 500 < x < 640 or 380 < y < 510:
				continue
			draw.rectangle((x, y, x + 110, y + 90), fill=(78, 70, 74))
			draw.rectangle((x + 8, y + 8, x + 102, y + 82), fill=(48, 44, 52))
			draw.rectangle((x + 18, y + 22, x + 40, y + 48), fill=(214, 168, 72))
			draw.rectangle((x + 62, y + 22, x + 84, y + 48), fill=(214, 168, 72))
			draw.rectangle((x + 46, y + 58, x + 64, y + 82), fill=(36, 32, 38))
	for x, y in ((500, 360), (640, 360), (500, 510), (640, 510)):
		draw.rectangle((x, y, x + 10, y + 28), fill=(40, 36, 34))
		draw.ellipse((x - 6, y - 16, x + 16, y + 6), fill=(232, 176, 64))
	return im


def main() -> None:
	frostfield().save("art/map/frostfield-zone.png")
	jade_forest().save("art/map/jade-forest-zone.png")
	lantern_city().save("art/map/lantern-city-zone.png")


if __name__ == "__main__":
	main()
