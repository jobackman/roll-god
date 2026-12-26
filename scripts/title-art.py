#!/usr/bin/env python3
"""Regenerate the weekly celebration textures (requires Pillow)."""
from math import cos, pi, sin
from pathlib import Path

from PIL import Image, ImageDraw

SOURCE = Path(__file__).resolve().with_suffix("")
MEDIA = SOURCE.parents[1] / "media"
SIZE = 128
SCALE = 4


def export_icon(name, bounds):
    with Image.open(SOURCE / (name + ".png")) as source:
        icon = source.convert("RGBA")
    icon.thumbnail(bounds, Image.Resampling.LANCZOS)
    texture = Image.new("RGBA", (SIZE, SIZE))
    texture.paste(icon, ((SIZE - icon.width) // 2, (SIZE - icon.height) // 2))
    texture.save(MEDIA / (name + ".tga"))


def points(coords):
    return [(round(x * SCALE), round(y * SCALE)) for x, y in coords]


def export_seal():
    seal = Image.new("RGBA", (SIZE * SCALE,) * 2)
    draw = ImageDraw.Draw(seal)
    for radius, opacity in [(58, 160), (55, 85), (41, 135), (38, 65)]:
        draw.ellipse(points([(64 - radius, 64 - radius), (64 + radius, 64 + radius)]),
                     outline=(255, 255, 255, opacity), width=SCALE)

    def inscribe(angle, coords, opacity):
        offset = [(64 + r * cos(angle) - s * sin(angle), 64 + r * sin(angle) + s * cos(angle))
                  for r, s in coords]
        draw.line(points(offset), (255, 255, 255, opacity), SCALE, joint="curve")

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
    seal.resize((SIZE, SIZE), Image.Resampling.LANCZOS).save(MEDIA / "WeeklySeal.tga")


if __name__ == "__main__":
    export_icon("WeeklyCrown", (112, 94))
    export_icon("WeeklyCurse", (106, 98))
    export_seal()
