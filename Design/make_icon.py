#!/usr/bin/env python3
"""Generates the Teleprompter app icon.

The mark is a dark prompter screen with script lines, an amber "current word"
and a listening indicator (caret + sound arcs). Everything is drawn at 4x and
downsampled with Lanczos for clean edges.

Outputs:
  Resources/AppIcon.iconset/*.png
  Resources/AppIcon.icns
  Resources/AppIcon-1024.png
"""

from __future__ import annotations

import math
import os
import subprocess

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

S = 4                      # supersampling factor
SIZE = 1024                # final icon edge
W = SIZE * S               # working canvas edge

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RESOURCES = os.path.join(ROOT, "Resources")
ICONSET = os.path.join(RESOURCES, "AppIcon.iconset")

# Palette (matches the app's dark + amber theme)
BG_TOP = (17, 24, 41)
BG_BOTTOM = (34, 47, 78)
CARD_TOP = (58, 74, 110)
CARD_BOTTOM = (36, 48, 72)
WHITE = (243, 246, 251)
AMBER = (255, 198, 61)
AMBER_BRIGHT = (255, 220, 120)


def p(value: float) -> int:
    return int(round(value * S))


def linear_gradient(size: tuple[int, int], top: tuple[int, int, int],
                    bottom: tuple[int, int, int]) -> Image.Image:
    height, width = size
    yy = np.linspace(0.0, 1.0, height, dtype=np.float32)[:, None]
    arr = np.zeros((height, width, 4), dtype=np.float32)
    for channel in range(3):
        arr[..., channel] = top[channel] * (1.0 - yy) + bottom[channel] * yy
    arr[..., 3] = 255.0
    return Image.fromarray(arr.astype(np.uint8), "RGBA")


def radial_glow(center: tuple[float, float], radius: float,
                color: tuple[int, int, int], strength: float) -> Image.Image:
    yy, xx = np.mgrid[0:W, 0:W].astype(np.float32)
    distance_sq = (xx - p(center[0])) ** 2 + (yy - p(center[1])) ** 2
    alpha = np.exp(-distance_sq / (2.0 * (p(radius) ** 2))) * strength * 255.0
    arr = np.zeros((W, W, 4), dtype=np.float32)
    arr[..., 0] = color[0]
    arr[..., 1] = color[1]
    arr[..., 2] = color[2]
    arr[..., 3] = alpha
    return Image.fromarray(arr.astype(np.uint8), "RGBA")


def rounded_mask(rect: tuple[float, float, float, float], radius: float) -> Image.Image:
    mask = Image.new("L", (W, W), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        [p(rect[0]), p(rect[1]), p(rect[2]), p(rect[3])],
        radius=p(radius),
        fill=255,
    )
    return mask


def blurred_shadow(mask: Image.Image, offset_y: float, blur: float,
                   opacity: float) -> Image.Image:
    shifted = Image.new("L", (W, W), 0)
    shifted.paste(mask, (0, p(offset_y)))
    shadow = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    shadow.putalpha(shifted.point(lambda value: int(value * opacity)))
    return shadow.filter(ImageFilter.GaussianBlur(p(blur)))


def capsule(draw: ImageDraw.ImageDraw, x: float, y: float, width: float,
            height: float, color: tuple[int, int, int, int]) -> None:
    draw.rounded_rectangle(
        [p(x), p(y), p(x + width), p(y + height)],
        radius=p(height / 2.0),
        fill=color,
    )


def sound_arc(draw: ImageDraw.ImageDraw, cx: float, cy: float, radius: float,
              start: float, end: float, color: tuple[int, int, int, int],
              stroke: float) -> None:
    draw.arc(
        [p(cx - radius), p(cy - radius), p(cx + radius), p(cy + radius)],
        start=start,
        end=end,
        fill=color,
        width=p(stroke),
    )
    # Rounded caps.
    half = stroke / 2.0
    for angle in (start, end):
        radians = math.radians(angle)
        ex = cx + radius * math.cos(radians)
        ey = cy + radius * math.sin(radians)
        draw.ellipse(
            [p(ex - half), p(ey - half), p(ex + half), p(ey + half)],
            fill=color,
        )


def build_master() -> Image.Image:
    # --- Outer squircle + shadow -------------------------------------------
    squircle = rounded_mask((72, 72, SIZE - 72, SIZE - 72), 208)

    canvas = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    canvas = Image.alpha_composite(canvas, blurred_shadow(squircle, 30, 42, 0.55))

    background = linear_gradient((W, W), BG_TOP, BG_BOTTOM)
    background = Image.alpha_composite(
        background,
        radial_glow((700, 520), 250, AMBER, 0.22),
    )
    # Gentle top-left sheen; no heavy vignette so the squircle edge stays
    # visible against dark desktops.
    background = Image.alpha_composite(
        background,
        radial_glow((300, 220), 420, (120, 150, 210), 0.10),
    )

    background.putalpha(squircle)
    canvas = Image.alpha_composite(canvas, background)

    # Thin rim light.
    rim = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    ImageDraw.Draw(rim).rounded_rectangle(
        [p(72), p(72), p(SIZE - 72), p(SIZE - 72)],
        radius=p(208),
        outline=(255, 255, 255, 64),
        width=p(3),
    )
    canvas = Image.alpha_composite(canvas, rim)

    # --- Prompter screen ----------------------------------------------------
    card = (202, 300, 822, 726)
    card_mask = rounded_mask(card, 48)

    canvas = Image.alpha_composite(
        canvas,
        blurred_shadow(card_mask, 22, 30, 0.5),
    )

    card_fill = linear_gradient((W, W), CARD_TOP, CARD_BOTTOM)
    card_fill.putalpha(card_mask)
    canvas = Image.alpha_composite(canvas, card_fill)

    overlay = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay)

    draw.rounded_rectangle(
        [p(card[0]), p(card[1]), p(card[2]), p(card[3])],
        radius=p(48),
        outline=(255, 255, 255, 52),
        width=p(2),
    )
    # Soft top highlight on the screen.
    draw.rounded_rectangle(
        [p(card[0] + 30), p(card[1] + 2), p(card[2] - 30), p(card[1] + 4)],
        radius=p(1),
        fill=(255, 255, 255, 20),
    )

    # Script lines. The third line is the active one.
    capsule(draw, 262, 368, 360, 32, (243, 246, 251, 110))  # spoken
    capsule(draw, 262, 438, 300, 32, (243, 246, 251, 185))  # previous
    capsule(draw, 262, 512, 120, 36, (243, 246, 251, 110))  # spoken prefix
    capsule(draw, 262, 616, 312, 30, (243, 246, 251, 70))   # upcoming

    canvas = Image.alpha_composite(canvas, overlay)

    # --- Glowing current word + caret --------------------------------------
    glow_layer = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    glow_draw = ImageDraw.Draw(glow_layer)
    capsule(glow_draw, 398, 506, 104, 46, AMBER + (190,))
    capsule(glow_draw, 520, 494, 13, 72, AMBER_BRIGHT + (190,))
    glow_layer = glow_layer.filter(ImageFilter.GaussianBlur(p(14)))
    canvas = Image.alpha_composite(canvas, glow_layer)

    accent = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    accent_draw = ImageDraw.Draw(accent)
    capsule(accent_draw, 398, 506, 104, 46, AMBER + (255,))
    capsule(accent_draw, 520, 494, 13, 72, AMBER_BRIGHT + (255,))

    # --- Listening arcs -----------------------------------------------------
    # Arc angles are measured from 3 o'clock and grow clockwise in PIL.
    sound_arc(accent_draw, 560, 528, 50, -52, 52, AMBER + (235,), 16)
    sound_arc(accent_draw, 560, 528, 92, -52, 52, AMBER + (150,), 12)
    sound_arc(accent_draw, 560, 528, 134, -52, 52, AMBER + (75,), 8)

    canvas = Image.alpha_composite(canvas, accent)
    return canvas


def export(master: Image.Image) -> None:
    os.makedirs(ICONSET, exist_ok=True)

    master_1024 = master.resize((SIZE, SIZE), Image.Resampling.LANCZOS)
    master_1024.save(os.path.join(RESOURCES, "AppIcon-1024.png"))

    variants = [
        (16, 1), (16, 2),
        (32, 1), (32, 2),
        (128, 1), (128, 2),
        (256, 1), (256, 2),
        (512, 1), (512, 2),
    ]
    for base, scale in variants:
        edge = base * scale
        suffix = "" if scale == 1 else "@2x"
        filename = f"icon_{base}x{base}{suffix}.png"
        master.resize((edge, edge), Image.Resampling.LANCZOS).save(
            os.path.join(ICONSET, filename)
        )
        print("wrote", filename, f"{edge}x{edge}")

    icns_path = os.path.join(RESOURCES, "AppIcon.icns")
    subprocess.run(
        ["iconutil", "-c", "icns", ICONSET, "-o", icns_path],
        check=True,
    )
    print("wrote", icns_path)


def preview(path: str) -> None:
    """Prints a small ASCII preview so the mark can be sanity checked."""
    image = Image.open(path).convert("RGBA").resize((48, 48), Image.Resampling.LANCZOS)
    chars = " .:-=+*#%@"
    for y in range(48):
        row = []
        for x in range(48):
            r, g, b, a = image.getpixel((x, y))
            if a < 24:
                row.append(" ")
                continue
            if r > 120 and g > 80 and b < 90 and r > b * 1.5:
                row.append("A")
                continue
            luminance = (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255.0
            row.append(chars[min(len(chars) - 1, int(luminance * len(chars)))])
        print("".join(row))


if __name__ == "__main__":
    master_image = build_master()
    export(master_image)
    preview(os.path.join(RESOURCES, "AppIcon-1024.png"))
