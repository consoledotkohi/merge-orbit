"""Export transparent character portraits with Chrome and Pillow."""
import json
import re
import tempfile
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageChops
from export_item_art import ROOT, CONTENTS_FOLDER, render

SOURCE = Path(ROOT) / "design/art/characters"
OUTPUT = Path(ROOT) / "ios/MergeOrbit/Assets.xcassets/Characters"

# Confirmed guest IDs. Each face SVG already frames the bust in a 5:4 window;
# the export widens it to a square so the portrait fills the round chips.
GUESTS = ["tinkerbot", "porong", "pengla", "fros", "murimuri", "kkumul", "octo",
          "lumiwhale", "sparky", "lepto", "echoling", "owlprof", "oldlumen", "nova"]


def portrait_light(image):
    # Soft cool edge against the navy panel, with a common upper-left key
    # and lower-right contact shadow. Preserve transparency beyond the rim.
    alpha = image.getchannel("A")
    rim = alpha.filter(ImageFilter.MaxFilter(7)).filter(ImageFilter.GaussianBlur(1))
    shadow = Image.new("RGBA", image.size, "#050923")
    shadow.putalpha(ImageChops.offset(alpha, 2, 4).filter(ImageFilter.GaussianBlur(2)).point(lambda a: a * .42))
    edge = Image.new("RGBA", image.size, "#cbdeff")
    edge.putalpha(rim.point(lambda a: a * .55))
    light = Image.linear_gradient("L").resize(image.size)
    light = Image.blend(light, light.transpose(Image.Transpose.TRANSPOSE), .5)
    shade = Image.new("RGBA", image.size, "#141340")
    shade.putalpha(light.point(lambda v: max(0, v - 135) * .40))
    shine = Image.new("RGBA", image.size, "#fff9e9")
    shine.putalpha(light.point(lambda v: max(0, 105 - v) * .28))
    lit = Image.alpha_composite(Image.alpha_composite(image, shade), shine)
    lit.putalpha(alpha)
    return Image.alpha_composite(Image.alpha_composite(shadow, edge), lit)


def export(source, tmp, window=None):
    name = source.stem
    svg = source.read_text()
    guest = name.removesuffix("-face")
    if guest in GUESTS:
        x, y, w, h = map(float, re.search(r'viewBox="([^"]+)"', svg).group(1).split())
        window = (x, y - (w - h) * .6, w)
        if guest == "murimuri" and '<path d="M140,86' in svg:
            # Speech bubbles are separate UI in the order strip.
            svg = svg[:svg.index('<path d="M140,86')] + '</svg>'
    if window:
        x, y, side = window
        svg = re.sub('viewBox="[^"]+"', f'viewBox="{x} {y} {side} {side}"', svg, count=1)
    file = tmp / "portrait.svg"
    file.write_text(svg)
    # Render oversampled, including filters unsupported by the asset compiler.
    png = tmp / "portrait-face.png"
    render(str(file), str(png))
    image = Image.open(png).convert("RGBA")
    if guest in GUESTS or name.startswith(("yuri-", "leo-")):
        mask = Image.new("L", image.size)
        draw = ImageDraw.Draw(mask)
        draw.ellipse((0, 0, image.width-1, image.height-1), fill=255)
        if guest in ("pengla", "kkumul", "tinkerbot", "sparky", "nova"):
            # Keep the antenna tips inside the square above the circular bust.
            draw.rectangle((image.width // 8, 0, 7 * image.width // 8, image.height // 2), fill=255)
        image = Image.composite(image, Image.new("RGBA", image.size), mask)
    result = Image.new("RGBA", (288, 288))
    result.paste(image.resize((276, 276), Image.Resampling.LANCZOS), (6, 6))
    if guest in GUESTS:
        result = portrait_light(result)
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
        for identifier in GUESTS:
            export(SOURCE / f"customers/{identifier}-face.svg", tmp)
        for file in sorted((SOURCE / "vivo").glob("vivo-face-*.svg")):
            export(file, tmp, (11, 9, 174))
        for file in sorted((SOURCE / "yuri").glob("yuri-face-*.svg")):
            export(file, tmp, (19, 1, 162))
        for file in sorted((SOURCE / "leo").glob("leo-face-*.svg")):
            export(file, tmp, (20, 0, 160))


if __name__ == "__main__":
    main()
