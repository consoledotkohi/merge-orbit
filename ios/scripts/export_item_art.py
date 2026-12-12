#!/usr/bin/env python3
"""
design/art/items/<체인>/NN-*.svg → ios/MergeOrbit/Assets.xcassets/Items/<체인>-<단계>.imageset
design/art/items/generators/*.svg → .../Items/<파일이름>.imageset

Xcode의 SVG 렌더러는 feGaussianBlur 같은 필터를 지원하지 않아서
headless Chrome으로 투명 배경 PNG를 뽑는다.

사용법: python3 ios/scripts/export_item_art.py
"""
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SRC = os.path.join(ROOT, "design", "art", "items")
DST = os.path.join(ROOT, "ios", "MergeOrbit", "Assets.xcassets", "Items")
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
SIZE = 240  # 셀 최대 약 60pt × @3x 보다 약간 큼

CONTENTS_FOLDER = {"info": {"author": "xcode", "version": 1}, "properties": {"provides-namespace": False}}


def render(svg_path: str, png_path: str) -> None:
    with tempfile.TemporaryDirectory() as tmp:
        html = os.path.join(tmp, "page.html")
        with open(svg_path, encoding="utf-8") as f:
            svg = f.read()
        svg = re.sub(r'width="\d+" height="\d+"', f'width="{SIZE}" height="{SIZE}"', svg, count=1)
        with open(html, "w", encoding="utf-8") as f:
            f.write(f"<html><body style='margin:0;background:transparent'>{svg}</body></html>")
        subprocess.run(
            [CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars",
             "--default-background-color=00000000", f"--window-size={SIZE},{SIZE}",
             f"--screenshot={png_path}", "file://" + html],
            check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
        )


def write_imageset(name: str, svg_path: str) -> None:
    folder = os.path.join(DST, f"{name}.imageset")
    os.makedirs(folder, exist_ok=True)
    render(svg_path, os.path.join(folder, f"{name}.png"))
    contents = {
        "images": [{"filename": f"{name}.png", "idiom": "universal", "scale": "3x"}],
        "info": {"author": "xcode", "version": 1},
    }
    with open(os.path.join(folder, "Contents.json"), "w") as f:
        json.dump(contents, f, indent=2)


def main() -> None:
    if not os.path.exists(CHROME):
        sys.exit("Google Chrome이 필요합니다: " + CHROME)
    shutil.rmtree(DST, ignore_errors=True)
    os.makedirs(DST)
    with open(os.path.join(DST, "Contents.json"), "w") as f:
        json.dump(CONTENTS_FOLDER, f, indent=2)

    count = 0
    for chain in sorted(os.listdir(SRC)):
        chain_dir = os.path.join(SRC, chain)
        if not os.path.isdir(chain_dir):
            continue
        for file in sorted(os.listdir(chain_dir)):
            if not file.endswith(".svg"):
                continue
            if chain == "generators":
                name = file[:-4]
            else:
                match = re.match(r"(\d+)-", file)
                if not match:
                    continue
                name = f"{chain}-{int(match.group(1))}"
            write_imageset(name, os.path.join(chain_dir, file))
            count += 1
            print(f"  {name}")
    print(f"{count}개 내보냄 → {os.path.relpath(DST, ROOT)}")


if __name__ == "__main__":
    main()
