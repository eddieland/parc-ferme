#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.11"
# dependencies = ["numpy", "pillow"]
# ///
"""Remakes every app icon and car cut-out from lime.png. Run it with `uv run design/recolor.py`.

Each pixel is read as a mix of the car's lime, the ground's blue and the sheet's white. Swapping the first two
recolours the picture and keeps its light and shade. The sheet, tyres and outline stay as they are.
"""

import json
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
ICONS = ROOT / "App/Assets.xcassets"
CARS = ROOT / "Packages/ParcFermeKit/Sources/ParcFermeKit/Resources"

# Theme ID: car, ground. The IDs and grounds must match Theme.swift.
THEMES = {
    "lime": (0x9EE00A, 0x33C6FB),
    "ice": (0x00CDB8, 0x66737B),
    "redHot": (0xE3141E, 0xFFCF24),
    "charge": (0x2446B4, 0xF2444C),
    "tangerine": (0xFF8000, 0x4CC3F7),
    "runway": (0xCDA349, 0x1D6B4A),
    "blueberry": (0x3A5CFF, 0xE6EBF8),
    "workshop": (0xE00025, 0xC9CED3),
    "disco": (0xC3C9CE, 0xEE1237),
    "riptide": (0x1257F0, 0x9AD8FF),
    "loaded": (0x007F66, 0xCFE83A),
    "blackTie": (0x3A4048, 0xDCBC72),
}
OUTLINE = 0x10183A
CAR_WIDTH = 480


def rgb(value):
    return np.array([value >> 16, value >> 8 & 255, value & 255]) / 255


def smoothstep(low, high, x):
    t = np.clip((x - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


def write_json(folder, extra):
    info = {"info": {"author": "xcode", "version": 1}}
    folder.mkdir(parents=True, exist_ok=True)
    (folder / "Contents.json").write_text(json.dumps(extra | info, indent=2) + "\n")


def to_image(pixels):
    return Image.fromarray(np.round(np.clip(pixels, 0, 1) * 255).astype(np.uint8))


def save_car(pixels, path):
    image = to_image(pixels)
    image.thumbnail((CAR_WIDTH, CAR_WIDTH), Image.Resampling.LANCZOS)
    image.save(path, optimize=True)


master = np.asarray(Image.open(ROOT / "design/lime.png").convert("RGB")) / 255
lime, blue = (rgb(value) for value in THEMES["lime"])
mix = master @ np.linalg.inv(np.array([lime, blue, np.ones(3)]))
car = np.maximum(mix[..., :1], 0)
# The sheet and tyres are faintly blue, so only strongly blue pixels count as ground.
ground = np.maximum(mix[..., 1:2], 0) * smoothstep(0.22, 0.5, mix[..., 1:2])
alpha = 1 - smoothstep(0.3, 0.5, mix[..., 1:2])
rows, columns = (np.flatnonzero((alpha[..., 0] > 0.5).any(axis=axis)) for axis in (1, 0))
crop = np.s_[rows[0] : rows[-1] + 1, columns[0] : columns[-1] + 1]

write_json(ICONS, {})
CARS.mkdir(parents=True, exist_ok=True)
for theme, (car_color, ground_color) in THEMES.items():
    painted = master + car * (rgb(car_color) - lime)

    name = "AppIcon" if theme == "lime" else f"AppIcon-{theme}"
    icon = ICONS / f"{name}.appiconset"
    image = {"filename": "icon.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}
    write_json(icon, {"images": [image]})
    to_image(painted + ground * (rgb(ground_color) - blue)).save(icon / "icon.png", optimize=True)

    # Every edge of the car and sheet is the navy outline, so no ground colour shows through it.
    cutout = np.where(alpha < 1, rgb(OUTLINE), painted)
    save_car(np.concatenate([cutout, alpha], axis=2)[crop], CARS / f"car-{theme}.png")
