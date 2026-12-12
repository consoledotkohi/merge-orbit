"""Export transparent character portraits with Chrome and Pillow."""
import json
import re
import tempfile
from pathlib import Path

from PIL import Image, ImageDraw
from export_item_art import ROOT, CONTENTS_FOLDER, render

SOURCE = Path(ROOT) / "design/art/characters"
OUTPUT = Path(ROOT) / "ios/MergeOrbit/Assets.xcassets/Characters"

# Square windows centered on the face in each original illustration.
WINDOWS = {
    "tinkerbot": (23, 66, 154),
    "porong": (15, 84, 170),
    "pengla": (45, 41, 110),
    "fros": (37, 88, 126),
    "murimuri": (31, 48, 138),
    "kkumul": (14, 78, 110),
    "octo": (34, 50, 132),
    "lumiwhale": (6, 95, 128),
}


def export(source, tmp, window=None):
    name = source.stem
    svg = source.read_text()
    if window:
        x, y, side = window
        svg = re.sub('viewBox="[^"]+"', f'viewBox="{x} {y} {side} {side}"', svg, count=1)
    file = tmp / "portrait.svg"
    file.write_text(svg)
    # Render oversampled, including filters unsupported by the asset compiler.
    png = tmp / "portrait-face.png"
    render(str(file), str(png))
    image = Image.open(png).convert("RGBA")
    if window and name != "vivo-face-joy":
        mask = Image.new("L", image.size)
        ImageDraw.Draw(mask).ellipse((0, 0, image.width-1, image.height-1), fill=255)
        image = Image.composite(image, Image.new("RGBA", image.size), mask)
    result = Image.new("RGBA", (288, 288))
    result.paste(image.resize((276, 276), Image.Resampling.LANCZOS), (6, 6))
    folder = OUTPUT / f"{name}.imageset"
    folder.mkdir(exist_ok=True)
    result.save(folder / f"{name}.png")
    contents = {
        "images": [{"filename": f"{name}.png", "idiom": "universal", "scale": "3x"}],
        "info": CONTENTS_FOLDER["info"],
    }
    (folder / "Contents.json").write_text(json.dumps(contents, indent=2) + "\n")


def main():
    OUTPUT.mkdir(exist_ok=True)
    (OUTPUT / "Contents.json").write_text(json.dumps(CONTENTS_FOLDER, indent=2) + "\n")
    with tempfile.TemporaryDirectory() as directory:
        tmp = Path(directory)
        for identifier, window in WINDOWS.items():
            export(SOURCE / f"customers/{identifier}-face.svg", tmp, window)
        for file in sorted((SOURCE / "customers/drafts").glob("*-face.svg")):
            export(file, tmp)
        export(SOURCE / "vivo/vivo-face-joy.svg", tmp, (11, 9, 174))
        for file in sorted((SOURCE / "yuri").glob("yuri-face-*.svg")):
            export(file, tmp, (19, 1, 162))


if __name__ == "__main__":
    main()
