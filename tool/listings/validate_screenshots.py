#!/usr/bin/env python3
"""Validate the committed App Store screenshot set."""

from __future__ import annotations

import argparse
from pathlib import Path

from PIL import Image

SCENES = ("day-view", "note-editor", "tags", "search")
PROFILES = {
    "iphone-6.9": ("iphone-6.9", (1320, 2868)),
    "ipad-13": ("ipad-13", (2064, 2752)),
}
BLACK = (0, 0, 0, 255)


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--profile",
        choices=("all", *PROFILES),
        default="all",
        help="profile to validate; all requires the complete eight-file set",
    )
    parser.add_argument("--input-dir", type=Path, required=True)
    return parser.parse_args()


def expected_names(profile_names: list[str]) -> set[str]:
    return {
        f"{PROFILES[profile][0]}-{scene}.png"
        for profile in profile_names
        for scene in SCENES
    }


def validate_profile(input_dir: Path, profile: str) -> None:
    prefix, expected_size = PROFILES[profile]
    for scene in SCENES:
        path = input_dir / f"{prefix}-{scene}.png"
        if not path.is_file():
            raise SystemExit(f"missing screenshot: {path}")

        with Image.open(path) as image:
            if image.format != "PNG":
                raise SystemExit(f"{path} is not a PNG")
            if image.size != expected_size:
                raise SystemExit(
                    f"{path} must be {expected_size[0]}x{expected_size[1]}, "
                    f"got {image.size[0]}x{image.size[1]}"
                )
            rgba = image.convert("RGBA")
            corner = rgba.getpixel((0, 0))
            neighbour = rgba.getpixel((3, 0))

        if corner == BLACK:
            raise SystemExit(f"{path} has a black corner artefact: {corner}")
        if corner != neighbour:
            raise SystemExit(
                f"{path} corner does not match neighbouring background: "
                f"(0,0)={corner}, (3,0)={neighbour}"
            )

        print(
            f"{path}: size={expected_size[0]}x{expected_size[1]} "
            f"corner={corner} neighbour={neighbour}"
        )


def main() -> None:
    args = parse_args()
    input_dir = args.input_dir
    profiles = list(PROFILES) if args.profile == "all" else [args.profile]

    if args.profile == "all":
        expected = expected_names(profiles)
        actual = {path.name for path in input_dir.glob("*.png")}
        if actual != expected:
            missing = sorted(expected - actual)
            unexpected = sorted(actual - expected)
            raise SystemExit(
                f"screenshot set must contain exactly {len(expected)} files; "
                f"missing={missing}, unexpected={unexpected}"
            )

    for profile in profiles:
        validate_profile(input_dir, profile)


if __name__ == "__main__":
    main()
