"""Export transparent character portraits with Chrome and Pillow."""
import json
import re
import tempfile
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageChops
from export_item_art import ROOT, CONTENTS_FOLDER, render

SOURCE = Path(ROOT) / "design/art/characters"
OUTPUT = Path(ROOT) / "ios/MergeOrbit/Assets.xcassets/Characters"

# Eye coordinates in the original SVGs. Aim just below center to allow
# space for headgear without making the smaller faces recede in the row.
FRAMING = {
    # name: (horizontal center, eye line, width)
    "tinkerbot": (100, 160, 119),
    "porong": (100, 190, 131),
    "pengla": (100, 104, 106),
    "fros": (100, 150, 117),
    "murimuri": (100, 134, 110),
    "kkumul": (67, 150, 82),
    "octo": (100, 146, 114),
    "lumiwhale": (78, 152, 134),
    "electric": (60, 64, 118),
    "lizard": (60, 64, 115),
    "echo": (60, 64, 115),
    "owl": (60, 64, 122),
    "keeper": (60, 67, 124),
    "starchild": (60, 64, 118),
}

# Compact tall accessories only in the portrait export. Anchor their bases
# to the head, leaving the original full-body art and facial features intact.
ACCESSORIES = {
    # first path, following element, transform
    "tinkerbot": ('<path d="M114,118', '<ellipse cx="100" cy="162"', 'translate(51 60) scale(.57 .50)'),
    "porong": ('<path d="M84,160', '<path d="M42,242', 'translate(28 74) scale(.72 .54)'),
    "murimuri": ('<path d="M100,104', '<ellipse cx="100" cy="108"', 'translate(52 54) scale(.48)'),
    "kkumul": ('<path d="M56,124', '<ellipse cx="66" cy="126"', 'translate(27 53) scale(.60 .58)'),
    "octo": ('<path d="M58,104', '</svg>', 'translate(8 28) scale(.92 .78)'),
}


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
    if guest in FRAMING:
        cx, eye, side = FRAMING[guest]
        window = (cx - side / 2, eye - side * .55, side)
        if guest in ACCESSORIES:
            start, end, transform = ACCESSORIES[guest]
            a = svg.index(start)
            b = svg.index(end, a)
            svg = f'{svg[:a]}<g transform="{transform}">{svg[a:b]}</g>{svg[b:]}'
        if guest == "porong":
            # Leave the spoon and motion marks outside the portrait.
            svg = svg[:svg.index('<g transform="rotate(22 160 200)')] + '</svg>'
        if guest == "murimuri":
            # Omit the raised hand when it is detached from the cropped body.
            svg = svg[:svg.index('<path d="M78,186')] + svg[svg.index('<g transform="translate(52 54)'):]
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
    if guest in ACCESSORIES or guest in ("pengla", "fros", "lumiwhale") or name.startswith("yuri-"):
        mask = Image.new("L", image.size)
        draw = ImageDraw.Draw(mask)
        draw.ellipse((0, 0, image.width-1, image.height-1), fill=255)
        if guest in ("pengla", "kkumul", "tinkerbot"):
            # Keep the antenna tips inside the square above the circular bust.
            draw.rectangle((image.width // 8, 0, 7 * image.width // 8, image.height // 2), fill=255)
        image = Image.composite(image, Image.new("RGBA", image.size), mask)
    result = Image.new("RGBA", (288, 288))
    result.paste(image.resize((276, 276), Image.Resampling.LANCZOS), (6, 6))
    if guest in FRAMING:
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
        for identifier in FRAMING:
            file = SOURCE / f"customers/{identifier}-face.svg"
            export(file if file.exists() else file.parent / "drafts" / file.name, tmp)
        export(SOURCE / "vivo/vivo-face-joy.svg", tmp, (11, 9, 174))
        for file in sorted((SOURCE / "yuri").glob("yuri-face-*.svg")):
            export(file, tmp, (19, 1, 162))


if __name__ == "__main__":
    main()
