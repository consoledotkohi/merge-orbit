#!/usr/bin/env python3
"""
화면용 아트를 Assets.xcassets로 내보낸다. export_item_art.py와 같이 headless Chrome으로 굽는다.

- Cutscenes/   cutscene-chN-NN          컷신 (JPEG, 불투명)
- Village/     village-chN-background   마을 배경 (JPEG)
               village-chN-<건물>-<단계>  건물 단계별 그림
               resident-<손님>-<idle|walk1|walk2>  마을 주민 걷기
- Cosmetics/   outfit-<이름>(-thumb), paint-<이름>(-thumb)
- Brand/       logo
- AppIcon.appiconset  app-icon/icon-a.svg 하나만 (icon-b, icon-c는 보관용)

사용법: python3 ios/scripts/export_screen_art.py
"""
import json
import re
import shutil
import subprocess
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from export_item_art import CHROME, CONTENTS_FOLDER, ROOT

ART = Path(ROOT) / "design/art"
ASSETS = Path(ROOT) / "ios/MergeOrbit/Assets.xcassets"
INFO = {"author": "xcode", "version": 1}
SCRATCH = tempfile.TemporaryDirectory()


def render(svg_path: Path, out: Path, width: int, height: int, opaque=False) -> None:
    svg = svg_path.read_text()
    root = re.search(r"<svg\b[^>]*>", svg).group(0)
    sized = re.sub(r'\s(width|height)="[^"]*"', "", root)
    sized = sized.replace("<svg", f'<svg width="{width}" height="{height}"', 1)
    svg = svg.replace(root, sized, 1)
    with tempfile.TemporaryDirectory() as tmp:
        page = Path(tmp) / "page.html"
        page.write_text(f"<html><body style='margin:0;background:transparent'>{svg}</body></html>")
        png = Path(tmp) / "shot.png"
        command = [CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars",
                   "--default-background-color=00000000", f"--window-size={width},{height}",
                   f"--user-data-dir={tmp}/profile", f"--screenshot={png}", page.as_uri()]
        for attempt in range(4):
            # 여러 개를 동시에 띄우면 Chrome이 가끔 중간에 죽어서 다시 시도한다
            if subprocess.run(command, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0 \
                    and png.exists():
                break
        else:
            raise RuntimeError(f"렌더 실패: {svg_path}")
        if opaque:
            # 불투명한 큰 그림은 JPEG로 줄인다 (macOS 기본 sips)
            subprocess.run(["sips", "-s", "format", "jpeg", "-s", "formatOptions", "84", str(png), "--out", str(out)],
                           check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        else:
            shutil.move(png, out)


def imageset(folder: Path, name: str, source: Path, width: int, height: int, opaque=False) -> None:
    target = folder / f"{name}.imageset"
    target.mkdir(parents=True, exist_ok=True)
    filename = f"{name}.{'jpg' if opaque else 'png'}"
    render(source, target / filename, width, height, opaque)
    contents = {"images": [{"filename": filename, "idiom": "universal", "scale": "3x"}], "info": INFO}
    (target / "Contents.json").write_text(json.dumps(contents, indent=2) + "\n")


def group(name: str) -> Path:
    folder = ASSETS / name
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True)
    (folder / "Contents.json").write_text(json.dumps(CONTENTS_FOLDER, indent=2) + "\n")
    return folder


def jobs():
    cutscenes = group("Cutscenes")
    for file in sorted(ART.glob("cutscenes/ch*/ch*.svg")):
        chapter, number = re.match(r"(ch\d)-(\d\d)", file.stem).groups()
        # 900×1200 원본을 390pt 폭 @3x로
        yield cutscenes, f"cutscene-{chapter}-{number}", file, 1170, 1560, True

    village = group("Village")
    for chapter in sorted(ART.glob("village/ch*")):
        for file in sorted(chapter.glob("*.svg")):
            if file.stem == "background":
                yield village, f"village-{chapter.name}-background", file, 1170, 960, True
            else:
                # 120×120 건물, 화면에서 최대 약 142pt
                yield village, f"village-{chapter.name}-{file.stem}", file, 330, 330, False
    for file in sorted(ART.glob("characters/customers/village/*.svg")):
        wide = file.stem.startswith("lumiwhale")
        yield village, f"resident-{file.stem}", file, 384 if wide else 192, 192, False

    cosmetics = group("Cosmetics")
    for kind, prefix in (("yuri/outfits", "outfit"), ("vivo/paints", "paint")):
        for file in sorted(ART.glob(f"characters/{kind}/*.svg")):
            thumb = file.stem.endswith("-thumb")
            yield cosmetics, f"{prefix}-{file.stem}", file, 300 if thumb else 450, 300 if thumb else 585, False

    brand = group("Brand")
    yield brand, "logo", ART / "ui/logo.svg", 900, 570, False
    # 숫자와 알림 점은 SwiftUI가 그린다 (export_item_art.py의 위 줄 아이콘과 같은 방식)
    for name, crop, size in (("btn-merge", None, (216, 234)), ("topbar-core", "2 2 34 34", (120, 120))):
        svg = (ART / "ui/parts" / f"{name}.svg").read_text()
        svg = re.sub(r"<text\b.*?</text>", "", svg, flags=re.S)
        svg = re.sub(r'<circle [^>]*fill="#FF5F7A"[^>]*/>', "", svg)
        if crop:
            svg = re.sub(r'viewBox="[^"]+"', f'viewBox="{crop}"', svg, count=1)
        file = Path(SCRATCH.name) / f"{name}.svg"
        file.write_text(svg)
        yield brand, name, file, *size, False


def app_icon():
    folder = ASSETS / "AppIcon.appiconset"
    render(ART / "app-icon/icon-a.svg", folder / "icon-a.png", 1024, 1024)
    # 앱 아이콘에는 알파 채널이 없어야 한다
    subprocess.run(["sips", "-s", "format", "jpeg", str(folder / "icon-a.png"), "--out", str(folder / "icon.jpg")],
                   check=True, stdout=subprocess.DEVNULL)
    subprocess.run(["sips", "-s", "format", "png", str(folder / "icon.jpg"), "--out", str(folder / "icon-a.png")],
                   check=True, stdout=subprocess.DEVNULL)
    (folder / "icon.jpg").unlink()
    contents = {"images": [{"filename": "icon-a.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}],
                "info": INFO}
    (folder / "Contents.json").write_text(json.dumps(contents, indent=2) + "\n")


def main() -> None:
    work = list(jobs())
    with ThreadPoolExecutor(4) as pool:
        list(pool.map(lambda job: imageset(*job), work))
    app_icon()
    print(f"{len(work)}개 + 앱 아이콘 내보냄")


if __name__ == "__main__":
    main()
