#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.11"
# dependencies = ["numpy", "pillow"]
# ///
"""Remakes every app icon from icon-car.png and icon-name.png, and the watch's icon and the package's Lime cars from
countdown/.

Run it with `uv run design/recolor.py`.

Each pixel is read as a mix of the car's lime, the ground's blue and the sheet's white. Swapping the first two
recolours the picture and keeps its light and shade. The sheet, tyres and outline stay as they are.

The cars are recoloured when drawn, by the same method: see CarImage.swift in the package.
"""

import json
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
ICONS = ROOT / "App/Assets.xcassets"
WATCH_ICONS = ROOT / "Watch/Assets.xcassets"
CARS = ROOT / "Packages/ParcFermeKit/Sources/ParcFermeKit/Resources"

# Theme ID: car, ground. All three must match Theme.swift.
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
# The name on the ground is white, or navy where the ground is too light for white.
NAVY_NAMES = {"redHot", "blueberry", "workshop", "riptide", "loaded", "blackTie"}
ICON_SIZE = (1024, 1024)
# CoverStage in the package: its picture in countdown/.
STAGES = {
    "covered": "1-covered",
    "nose": "2-nose",
    "halo": "3-halo",
    "nearlyOff": "4-nearly-off",
    "uncovered": "5-uncovered",
}
CAR_WIDTH = 720
# The watch cuts its icon to a circle: the car alone fills that, and the name would not be read there.
WATCH_STAGE = "halo"
WATCH_CAR_WIDTH = 800
SHEET_LIFT = np.array([0.14, 0.24, 0.47])


def rgb(value):
    return np.array([value >> 16, value >> 8 & 255, value & 255]) / 255


def smoothstep(low, high, x):
    t = np.clip((x - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


def write_json(folder, extra):
    info = {"info": {"author": "xcode", "version": 1}}
    folder.mkdir(parents=True, exist_ok=True)
    (folder / "Contents.json").write_text(json.dumps(extra | info, indent=2) + "\n")


def write_icon(folder, platform):
    image = {"filename": "icon.png", "idiom": "universal", "platform": platform, "size": "1024x1024"}
    write_json(folder, {"images": [image]})


def to_image(pixels):
    return Image.fromarray(np.round(np.clip(pixels, 0, 1) * 255).astype(np.uint8))


def whiten_sheet(image):
    """The covered car's sheet is greyer than the others: this lifts its shadows to match, and leaves the dark parts."""
    pixels = np.asarray(image) / 255
    color = pixels[..., :3]
    sheet = smoothstep(0.3, 0.6, color.min(axis=-1, keepdims=True))
    color = 1 - (1 - color) * (1 - sheet * SHEET_LIFT)
    return to_image(np.concatenate([color, pixels[..., 3:]], axis=2))


def read_layer(name, mode):
    image = Image.open(ROOT / f"design/{name}.png").convert(mode)
    return np.asarray(image.resize(ICON_SIZE, Image.Resampling.LANCZOS)) / 255


master = read_layer("icon-car", "RGB")
# How much paint covers each pixel.
letters = read_layer("icon-name", "L")[..., None]
lime, blue = (rgb(value) for value in THEMES["lime"])
mix = master @ np.linalg.inv(np.array([lime, blue, np.ones(3)]))
car = np.maximum(mix[..., :1], 0)
# The sheet and tyres are faintly blue, so only strongly blue pixels count as ground.
ground = np.maximum(mix[..., 1:2], 0) * smoothstep(0.22, 0.5, mix[..., 1:2])

write_json(ICONS, {})
for theme, (car_color, ground_color) in THEMES.items():
    painted = master + car * (rgb(car_color) - lime)

    name = "AppIcon" if theme == "lime" else f"AppIcon-{theme}"
    icon = ICONS / f"{name}.appiconset"
    write_icon(icon, "ios")
    picture = np.clip(painted + ground * (rgb(ground_color) - blue), 0, 1)
    paint = rgb(OUTLINE) if theme in NAVY_NAMES else rgb(0xFFFFFF)
    to_image(picture * (1 - letters) + paint * letters).save(icon / "icon.png", optimize=True)

stages = {stage: Image.open(ROOT / f"design/countdown/{name}.png") for stage, name in STAGES.items()}
stages["covered"] = whiten_sheet(stages["covered"])
# One crop for all, so that the car stays in its place from stage to stage.
boxes = np.array([image.getbbox() for image in stages.values()])
box = (*boxes[:, :2].min(axis=0).tolist(), *boxes[:, 2:].max(axis=0).tolist())
size = (CAR_WIDTH, round(CAR_WIDTH * (box[3] - box[1]) / (box[2] - box[0])))
CARS.mkdir(parents=True, exist_ok=True)
for stage, image in stages.items():
    image.resize(size, Image.Resampling.LANCZOS, box=box).save(CARS / f"car-{stage}.png", optimize=True)

# In the middle of a ground that goes from the main icon's colour at the top to that at the bottom.
image = stages[WATCH_STAGE]
image = image.crop(image.getbbox())
image = image.resize(
    (WATCH_CAR_WIDTH, round(WATCH_CAR_WIDTH * image.height / image.width)), Image.Resampling.LANCZOS
)
top, bottom = (np.median(rows, axis=(0, 1)) for rows in (master[:20], master[-20:]))
watch = to_image(np.repeat(np.linspace(top, bottom, ICON_SIZE[1])[:, None], ICON_SIZE[0], axis=1))
watch.paste(image, tuple((full - part) // 2 for full, part in zip(ICON_SIZE, image.size)), image)
write_json(WATCH_ICONS, {})
write_icon(WATCH_ICONS / "AppIcon.appiconset", "watchos")
watch.save(WATCH_ICONS / "AppIcon.appiconset/icon.png", optimize=True)
