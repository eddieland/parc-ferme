#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.11"
# dependencies = ["imagequant", "numpy", "pillow", "resvg-py", "scipy"]
# ///
"""Prints each flat flag in this folder on cloth.png, and saves the small pictures in the package.

Run it with `uv run design/flags/print.py`, or name some codes to print only those. `--large FOLDER` writes large
pictures to that folder instead.

The flat flag is bent to follow the cloth's edges. The cloth's folds are then multiplied over it, where plain cloth
counts as pure white: there, a colour prints exactly. The outline is never touched.
"""

import argparse
import io
from pathlib import Path

import imagequant
import numpy as np
import resvg_py
from PIL import Image
from scipy import ndimage

FLAGS = Path(__file__).resolve().parent
RESOURCES = FLAGS.parent.parent / "Packages/ParcFermeKit/Sources/ParcFermeKit/Resources"

HEIGHT = 96
LARGE_HEIGHT = 640
# The cloth where no fold shades it.
PLAIN = np.array([247, 249, 253]) / 255
# How far the flat flag leans with the wave. At 0 its upright lines stay upright, and a disc turns into an egg. At 1 a
# disc stays round, and the upright lines lean a lot.
LEAN = 0.8
# Flags with a text that no fold may cross: the cloth is flat there, and keeps its folds only near the two ends.
FLAT_MIDDLE = {"sa"}


def smoothstep(low, high, x):
    t = np.clip((x - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


def edge(along, at, degree, trim):
    """A smooth curve through one edge of the cloth. It ignores the rounded corners and runs straight on past them."""
    low, high = np.quantile(along, [trim, 1 - trim])
    fitted = (along >= low) & (along <= high)
    curve = np.polynomial.Polynomial.fit(along[fitted], at[fitted], degree)

    def position(t):
        inside = np.clip(t, low, high)
        return curve(inside) + curve.deriv()(inside) * (t - inside)

    return position


class Cloth:
    def __init__(self, path):
        pixels = np.asarray(Image.open(path).convert("RGBA")) / 255
        # The drawing's alpha stops just short of both ends.
        alpha = np.clip((pixels[..., 3] - 0.03) / 0.95, 0, 1)
        rows, columns = np.where(alpha > 0.5)
        crop = np.s_[rows.min() - 1 : rows.max() + 2, columns.min() - 1 : columns.max() + 2]
        self.alpha, self.color = alpha[crop], pixels[..., :3][crop]

        light = self.color.mean(axis=-1)
        sheet = light > 0.5
        self.u, self.v = self.place(sheet)

        # The folds, read only from clean cloth and carried on under the outline. The blur takes the grain out.
        clean = ndimage.binary_erosion(sheet, iterations=5)
        nearest = ndimage.distance_transform_edt(~clean, return_distances=False, return_indices=True)
        folds = self.color[tuple(nearest)]
        folds = np.dstack([ndimage.gaussian_filter(folds[..., i], 3) for i in range(3)])
        self.shade = np.clip(folds / PLAIN, 0, 1)

        # How much of each pixel is cloth, not outline; and the outline alone, with the cloth's share taken away.
        ink = np.median(light[(self.alpha == 1) & (light < 0.2)])
        cover = np.clip((light - ink) / (folds.mean(axis=-1) - ink), 0, 1)
        cover[~ndimage.binary_dilation(sheet, iterations=4)] = 0
        cover[clean] = 1
        self.cover = cover[..., None]
        self.outline = np.where(clean[..., None], 0, self.color - folds * self.cover)

    @staticmethod
    def place(sheet):
        """Where each pixel is on the flat flag: 0 to 1 from the hoist, and 0 to 1 from the top."""
        height, width = sheet.shape
        y, x = np.mgrid[:height, :width].astype(float)
        columns = np.where(sheet.any(axis=0))[0]
        top = edge(columns, sheet[:, columns].argmax(axis=0), 7, 0.06)(x)
        bottom = edge(columns, height - sheet[::-1, columns].argmax(axis=0), 7, 0.06)(x)
        v = (y - top) / (bottom - top)

        rows = np.linspace(0.1, 0.9, 80)
        sides = [np.where(sheet & (abs(v - row) < 0.004))[1] for row in rows]
        left = edge(rows, np.array([side.min() for side in sides]), 3, 0)(v)
        right = edge(rows, np.array([side.max() + 1 for side in sides]), 3, 0)(v)
        u = (x - left) / (right - left)

        # Lean each point towards a right angle with the wave, except at the two ends, which are the cloth's own.
        slope = np.gradient(ndimage.gaussian_filter1d((top + bottom)[0] / 2, 20))
        fade = smoothstep(0, 0.25, 0.5 - abs(u - 0.5))
        return u + LEAN * slope * fade * (y - (top + bottom) / 2) / (right - left), v

    def print(self, flat, flat_middle=False):
        height, width = flat.shape[:2]
        at = [self.v * height - 0.5, self.u * width - 0.5]
        design = np.dstack([ndimage.map_coordinates(flat[..., i], at, order=1, mode="nearest") for i in range(3)])
        shade = self.shade
        if flat_middle:
            ends = smoothstep(0.3, 0.5, abs(self.u - 0.5))[..., None]
            shade = 1 - (1 - shade) * ends
        color = self.outline + design * shade * self.cover
        return np.dstack([color, self.alpha])


def render(path):
    picture = Image.open(io.BytesIO(bytes(resvg_py.svg_to_bytes(svg_path=str(path), width=2000))))
    return np.asarray(picture.convert("RGB")) / 255


def main():
    parser = argparse.ArgumentParser(description="Prints the flat flags on the cloth.")
    parser.add_argument("codes", nargs="*", help="the flags to print; all of them if none is named")
    parser.add_argument("--large", type=Path, metavar="FOLDER", help="write large pictures to this folder instead")
    parser.add_argument("--flat", type=Path, default=FLAGS, metavar="FOLDER", help="where the flat flags are")
    options = parser.parse_args()

    folder, tall = (options.large, LARGE_HEIGHT) if options.large else (RESOURCES, HEIGHT)
    folder.mkdir(parents=True, exist_ok=True)
    cloth = Cloth(FLAGS / "cloth.png")
    for code in options.codes or sorted(path.stem for path in options.flat.glob("*.svg")):
        pixels = cloth.print(render(options.flat / f"{code}.svg"), flat_middle=code in FLAT_MIDDLE)
        picture = Image.fromarray(np.round(np.clip(pixels, 0, 1) * 255).astype(np.uint8))
        size = (round(tall * picture.width / picture.height), tall)
        path = folder / f"flag-{code}.png"
        picture = picture.resize(size, Image.Resampling.LANCZOS)
        if not options.large:
            # 256 colours look the same at this size, and halve the file.
            picture = imagequant.quantize_pil_image(picture, dithering_level=0, max_colors=256)
        picture.save(path, optimize=True)
        print(f"{path.name}: {size[0]} by {size[1]}, {path.stat().st_size / 1000:.1f} KB")


if __name__ == "__main__":
    main()
