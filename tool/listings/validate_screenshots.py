#!/usr/bin/env python3
"""Check a composed screenshot set: files, sizes, format, corners and content."""

from __future__ import annotations

import argparse
from pathlib import Path

from PIL import Image, ImageChops, ImageColor

from compose_screenshots import Shot, all_shots, load_json

MAX_BAND = 0.20
BOTTOM = 0.10
# Share of the pixels in the bottom strip that must stand out from its background.
# One line of small text is 0.4% or more; an empty page is 0%.
MIN_CONTENT = 0.002
CORNER = 8


def content_share(strip: Image.Image) -> float:
    """Return how much of the strip stands out from its most common colour."""
    colours = strip.getcolors(strip.width * strip.height)
    background = Image.new("RGB", strip.size, max(colours)[1])
    difference = ImageChops.difference(strip, background).convert("L")
    return sum(difference.histogram()[25:]) / (strip.width * strip.height)


def check(shot: Shot, path: Path, profile: dict, settings: dict) -> str:
    width, height = profile["width"], profile["height"]
    band = profile["bandHeight"] if shot.captioned else 0
    with Image.open(path) as image:
        if image.format != "PNG" or image.mode != "RGB":
            raise SystemExit(f"{path} must be an RGB PNG without alpha, got {image.mode}")
        if image.size != (width, height):
            raise SystemExit(f"{path} must be {width}x{height}, got {image.size}")
        image.load()

    if band >= MAX_BAND * height:
        raise SystemExit(f"{path}: the caption band is {band / height:.1%} of the height")
    corner = image.crop((0, 0, CORNER, CORNER)).getcolors()
    if len(corner) != 1 or corner[0][1] == (0, 0, 0):
        raise SystemExit(f"{path}: the top left corner is not one background colour")
    if band:
        row = image.crop((0, 0, width, 1)).getcolors()
        if row != [(width, ImageColor.getrgb(settings["band"]))]:
            raise SystemExit(f"{path}: there is no caption band at the top")

    bottom = height - (profile["navBarHeight"] if shot.scene in settings["navBarScenes"] else 0)
    top = bottom - round((height - band) * BOTTOM)
    # The left half: the round button at the right is there on an empty page too.
    share = content_share(image.crop((0, top, width // 2, bottom)))
    if share < MIN_CONTENT:
        raise SystemExit(f"{path}: the lowest {BOTTOM:.0%} of the screen is empty ({share:.2%})")
    return f"{path.name} {'captioned' if band else 'plain'} bottom={share:.1%}"


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, required=True)
    parser.add_argument("profiles", nargs="+")
    args = parser.parse_args()
    captions = load_json("captions.json")
    settings = load_json("profiles.json")

    for name in args.profiles:
        shots = {shot.output_path(args.root, name): shot for shot in all_shots(captions)}
        found = set((args.root / "screenshots" / name).rglob("*.png"))
        if found != set(shots):
            missing = sorted(map(str, set(shots) - found))
            unexpected = sorted(map(str, found - set(shots)))
            raise SystemExit(f"{name}: missing={missing}, unexpected={unexpected}")
        for path, shot in shots.items():
            print(name, shot.language, check(shot, path, settings["profiles"][name], settings))


if __name__ == "__main__":
    main()
