#!/usr/bin/env python3
"""Compose the host-rendered app body with a clean iOS status-bar strip.

The Flutter capture is the 2691-pixel body below the status bar. The only
non-Flutter pixels in the final store assets are the 177-pixel iPhone
status-bar strip supplied independently of the output assets.
"""

from __future__ import annotations

import argparse
from pathlib import Path

from PIL import Image

WIDTH = 1320
HEIGHT = 2868
STATUS_BAR_HEIGHT = 177
RAW_HEIGHT = HEIGHT - STATUS_BAR_HEIGHT
CORNER_SIZE = 8
CORNER_REFERENCE = (CORNER_SIZE, CORNER_SIZE)
BLACK = (0, 0, 0, 255)
SCENES = {
    "day-view.raw.png": "iphone-6.9-day-view.png",
    "note-editor.raw.png": "iphone-6.9-note-editor.png",
    "tags.raw.png": "iphone-6.9-tags.png",
    "search.raw.png": "iphone-6.9-search.png",
}


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser()
    parser.add_argument("--status-bar-source", type=Path, required=True)
    parser.add_argument("--input-dir", type=Path, required=True)
    parser.add_argument("--output-dir", type=Path, required=True)
    return parser.parse_args()


def main() -> None:
    args = parse_args()
    status_bar = Image.open(args.status_bar_source).convert("RGBA")
    if status_bar.size != (WIDTH, STATUS_BAR_HEIGHT):
        raise SystemExit(
            "status-bar source must be "
            f"{WIDTH}x{STATUS_BAR_HEIGHT}, got {status_bar.size}"
        )
    corner = status_bar.getpixel((0, 0))
    background = status_bar.getpixel(CORNER_REFERENCE)
    corner_pixels = [
        status_bar.getpixel((x, y))
        for y in range(CORNER_SIZE)
        for x in range(CORNER_SIZE)
    ]
    if background == BLACK:
        raise SystemExit(
            "status-bar source has a black corner background: "
            f"{background} at {CORNER_REFERENCE}"
        )
    if any(pixel != background for pixel in corner_pixels):
        raise SystemExit(
            "status-bar source has a non-uniform corner: "
            f"(0,0)={corner}, background={background} at {CORNER_REFERENCE}"
        )

    args.output_dir.mkdir(parents=True, exist_ok=True)
    for raw_name, output_name in SCENES.items():
        raw_path = args.input_dir / raw_name
        if not raw_path.is_file():
            raise SystemExit(f"missing Flutter capture: {raw_path}")
        image = Image.open(raw_path).convert("RGBA")
        if image.size != (WIDTH, RAW_HEIGHT):
            raise SystemExit(
                f"{raw_path} must be {WIDTH}x{RAW_HEIGHT}, got {image.size}"
            )
        composed = Image.new("RGBA", (WIDTH, HEIGHT))
        composed.paste(status_bar, (0, 0))
        composed.paste(image, (0, STATUS_BAR_HEIGHT))
        composed.save(args.output_dir / output_name, format="PNG")
        print(f"composed {args.output_dir / output_name}")


if __name__ == "__main__":
    main()
