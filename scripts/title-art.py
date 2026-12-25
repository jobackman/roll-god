#!/usr/bin/env python3
"""Regenerate the weekly celebration textures (requires Pillow)."""
from math import cos, pi, sin
from pathlib import Path

from PIL import Image, ImageColor, ImageDraw

MEDIA = Path(__file__).resolve().parents[1] / "media"
SCALE = 4


def canvas(size):
    return Image.new("RGBA", (size * SCALE,) * 2)


def points(coords):
    return [(round(x * SCALE), round(y * SCALE)) for x, y in coords]


def polygon(img, coords, fill, outline=None, width=1):
    ImageDraw.Draw(img).polygon(points(coords), fill, outline, width * SCALE)


def line(img, coords, fill, width=1):
    ImageDraw.Draw(img).line(points(coords), fill, width * SCALE, joint="curve")


def disc(img, x, y, radius, fill, outline=None):
    bounds = [(x - radius, y - radius), (x + radius, y + radius)]
    ImageDraw.Draw(img).ellipse(points(bounds), fill, outline, SCALE)


def gradient(img, coords, top, bottom, outline):
    mask = Image.new("L", img.size)
    ImageDraw.Draw(mask).polygon(points(coords), 255)
    coat = Image.new("RGBA", img.size)
    draw = ImageDraw.Draw(coat)
    start, end = [ImageColor.getrgb(c) for c in (top, bottom)]
    low, high = min(y for _, y in coords) * SCALE, max(y for _, y in coords) * SCALE
    for y in range(low, high + 1):
        t = (y - low) / (high - low)
        color = tuple(round(a + (b - a) * t) for a, b in zip(start, end))
        draw.line((0, y, img.width, y), color)
    img.paste(coat, mask=mask)
    line(img, coords + coords[:1], outline, 3)


def save(img, name):
    img.resize((img.width // SCALE,) * 2, Image.Resampling.LANCZOS).save(MEDIA / (name + ".tga"))


crown = canvas(128)
brown = "#53280f"
gradient(crown, [(12, 39), (39, 62), (63, 24), (87, 62), (116, 39), (102, 91), (26, 91)],
         "#fffbbb", "#b96113", brown)
line(crown, [(18, 45), (39, 67), (63, 31), (88, 67), (111, 45)], "#fff4a8", 3)
polygon(crown, [(63, 49), (76, 67), (63, 84), (51, 67)], "#fff0a0", brown, 2)
polygon(crown, [(63, 53), (71, 67), (63, 80), (55, 67)], "#f6a72f")
polygon(crown, [(63, 53), (63, 67), (55, 67)], "#fffce0")
gradient(crown, [(24, 86), (103, 86), (107, 101), (21, 101)], "#fff09a", "#b76a22", brown)
line(crown, [(28, 91), (99, 91)], "#fff4b7", 2)
for x, y in [(13, 39), (63, 24), (115, 39)]:
    disc(crown, x, y, 6, "#efad3f", brown)
    disc(crown, x - 1, y - 2, 2, "#fff9cf")
save(crown, "WeeklyCrown")

curse = canvas(128)
outline = "#231132"
gradient(curse, [(11, 40), (58, 18), (108, 38), (62, 62)], "#dac0ef", "#875abc", outline)
gradient(curse, [(11, 40), (62, 62), (62, 111), (14, 88)], "#8b64ad", "#44236b", outline)
gradient(curse, [(62, 62), (108, 38), (108, 85), (62, 111)], "#9a70cb", "#583075", outline)
for x, y, radius in [(60, 38, 6), (27, 58, 4), (45, 80, 4), (27, 80, 4), (83, 75, 5), (96, 58, 4)]:
    disc(curse, x, y, radius, "#321747", "#bd8be8")
polygon(curse, [(69, 26), (82, 29), (76, 44), (86, 51), (75, 70), (84, 80), (63, 103),
                (75, 81), (65, 72), (77, 52), (66, 45)], "#2d173b")
line(curse, [(82, 29), (76, 44), (86, 51), (75, 70), (84, 80), (63, 103)], "#df9aff", 2)
save(curse, "WeeklyCurse")

seal = canvas(128)
draw = ImageDraw.Draw(seal)
for radius, opacity in [(58, 160), (55, 85), (41, 135), (38, 65)]:
    draw.ellipse(points([(64 - radius, 64 - radius), (64 + radius, 64 + radius)]),
                 outline=(255, 255, 255, opacity), width=SCALE)


def inscribe(angle, coords, opacity, width=1):
    offset = [(64 + r * cos(angle) - s * sin(angle), 64 + r * sin(angle) + s * cos(angle))
              for r, s in coords]
    line(seal, offset, (255, 255, 255, opacity), width)


# Engraved ticks and angular marks, not floating particles.
for i in range(24):
    angle = i * pi / 12
    if i % 3 == 0:
        inscribe(angle, [(58, -5), (63, 0), (58, 5), (53, 0), (58, -5)], 230)
    else:
        inscribe(angle, [(54, 0), (58, 0)], 145)
    if i % 2 == 0:
        glyph = [(44, -3), (51, -3), (48, 0), (51, 3), (44, 3)] if i % 4 else [
            (44, 0), (51, 0), (48, -3), (48, 3)]
        inscribe(angle, glyph, 195)
save(seal, "WeeklySeal")
