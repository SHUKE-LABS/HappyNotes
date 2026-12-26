#!/usr/bin/env python3
"""Turn the raw app captures into store screenshots.

Every scene gives two files: the plain screen, and a shorter screen under a
caption band. The app pixels are never scaled or cropped: the capture test
renders each screen at its final size. A contact sheet per set is for review.
"""

from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
from typing import Iterator, NamedTuple

from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
CORNER_RADIUS = 48
MAX_LINES = 2
LATIN_FONT = HERE.parents[1] / "assets/fonts/Baloo2-ExtraBold.ttf"
# The first font that exists is used: (file, index of the Simplified Chinese face).
CHINESE_FONTS = (
    (Path("/usr/share/fonts/opentype/noto/NotoSansCJK-Bold.ttc"), 2),
    (Path("/System/Library/Fonts/Hiragino Sans GB.ttc"), 2),
)


class Shot(NamedTuple):
    """One screenshot of the set."""

    language: str
    scene: str
    captioned: bool

    def raw_path(self, root: Path, profile: str) -> Path:
        kind = "short" if self.captioned else "full"
        return root / "raw" / self.language / f"{profile}-{self.scene}-{kind}.png"

    def output_path(self, root: Path, profile: str) -> Path:
        kind = "captioned" if self.captioned else "plain"
        return root / "screenshots" / profile / self.language / kind / f"{self.scene}.png"


def load_json(name: str) -> dict:
    return json.loads((HERE / name).read_text("utf-8"))


def all_shots(captions: dict) -> Iterator[Shot]:
    for language, scenes in captions.items():
        for scene in scenes:
            for captioned in (False, True):
                yield Shot(language, scene, captioned)


def caption_font(text: str, size: int) -> ImageFont.FreeTypeFont:
    if text.isascii():
        return ImageFont.truetype(str(LATIN_FONT), size)
    override = os.environ.get("LISTING_CHINESE_FONT")
    fonts = ((Path(override), 0),) if override else CHINESE_FONTS
    for path, index in fonts:
        if path.is_file():
            return ImageFont.truetype(str(path), size, index=index)
    raise SystemExit("no Chinese caption font found; set LISTING_CHINESE_FONT to one")


def split_lines(text: str) -> Iterator[str]:
    """Yield the text on one line, then every way to break it in two."""
    yield text
    for index in range(1, len(text)):
        if text[index - 1] == " " or (not text.isascii() and text[index - 1] in "，。、；：？"):
            yield f"{text[:index].rstrip()}\n{text[index:]}"


def draw_caption(canvas: Image.Image, text: str, band_height: int) -> None:
    """Centre the caption in the band, as large as it fits, in even lines."""
    draw = ImageDraw.Draw(canvas)
    max_width = canvas.width * 0.88
    max_height = band_height * 0.68
    for size in range(band_height // 4, 0, -2):
        font = caption_font(text, size)
        spacing = 0 if text.isascii() else size // 4
        fits = []
        for lines in split_lines(text):
            box = draw.multiline_textbbox((0, 0), lines, font=font, spacing=spacing, align="center")
            if box[2] - box[0] <= max_width and box[3] - box[1] <= max_height:
                fits.append((box[2] - box[0], box, lines))
        if fits:
            _, box, lines = min(fits)
            x = (canvas.width - box[0] - box[2]) / 2
            y = (band_height - box[1] - box[3]) / 2
            draw.multiline_text(
                (x, y), lines, font=font, spacing=spacing, align="center", fill="white"
            )
            return


def compose(raw: Image.Image, profile: dict, caption: str | None, band_colour: str) -> Image.Image:
    width, height = profile["width"], profile["height"]
    top = profile["bandHeight"] if caption else 0
    status = profile.get("statusBarHeight", 0)
    expected = (width, height - top - status)
    if raw.size != expected:
        raise SystemExit(f"raw capture must be {expected}, got {raw.size}")

    screen = Image.new("RGB", (width, height - top))
    if status:
        with Image.open(HERE / profile["statusBar"]) as strip:
            screen.paste(strip.convert("RGB"), (0, 0))
    screen.paste(raw.convert("RGB"), (0, status))
    if not caption:
        return screen

    canvas = Image.new("RGB", (width, height), band_colour)
    mask = Image.new("L", screen.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        (0, 0, width - 1, screen.height + CORNER_RADIUS), CORNER_RADIUS, fill=255
    )
    canvas.paste(screen, (0, top), mask)
    draw_caption(canvas, caption, top)
    return canvas


def contact_sheet(root: Path, profile: str, language: str, scenes: list[str]) -> Path:
    """Captioned screens in the first two rows, plain ones in the last two."""
    thumb_width, gap = 400, 16
    rows = [
        [Shot(language, scene, captioned) for scene in half]
        for captioned in (True, False)
        for half in (scenes[:4], scenes[4:])
    ]
    images = []
    for row in rows:
        for shot in row:
            with Image.open(shot.output_path(root, profile)) as image:
                ratio = thumb_width / image.width
                images.append(image.resize((thumb_width, round(image.height * ratio))))
    height = images[0].height
    sheet = Image.new("RGB", (4 * (thumb_width + gap) + gap, 4 * (height + gap) + gap), "#C9CBD6")
    for index, image in enumerate(images):
        row, column = divmod(index, 4)
        sheet.paste(image, (gap + column * (thumb_width + gap), gap + row * (height + gap)))
    path = root / "contact-sheets" / f"{profile}-{language}.jpg"
    path.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(path, quality=80, optimize=True)
    return path


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, required=True)
    parser.add_argument("profiles", nargs="+")
    args = parser.parse_args()
    captions = load_json("captions.json")
    settings = load_json("profiles.json")

    for profile in args.profiles:
        for shot in all_shots(captions):
            caption = captions[shot.language][shot.scene] if shot.captioned else None
            raw_path = shot.raw_path(args.root, profile)
            if not raw_path.is_file():
                raise SystemExit(f"missing capture: {raw_path}")
            output = shot.output_path(args.root, profile)
            output.parent.mkdir(parents=True, exist_ok=True)
            with Image.open(raw_path) as raw:
                compose(raw, settings["profiles"][profile], caption, settings["band"]).save(output)
        for language, scenes in captions.items():
            print(f"composed {contact_sheet(args.root, profile, language, list(scenes))}")


if __name__ == "__main__":
    main()
