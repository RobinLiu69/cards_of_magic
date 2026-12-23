#!/usr/bin/env python3
"""產生遊戲用的精簡中文字型（只保留遊戲文字用到的字）。

用法：
    pip install fonttools
    python3 scripts/build_fonts.py [--src 原始字型資料夾]

內文用霞鶩文楷（LXGW WenKai TC），標題用仙人掌明體（Cactus Classical Serif），都是 SIL OFL 授權，原始檔不在 repo 裡；
沒有指定 --src 時會從 Google Fonts 的 GitHub 下載到 ~/.cache/cards_of_magic_fonts。
遊戲中沒被收錄的字（例如玩家輸入的名字）會改用系統字型顯示。
"""

import argparse
import sys
import urllib.request
from pathlib import Path

from fontTools import subset
from fontTools.ttLib import TTFont

ROOT = Path(__file__).resolve().parent.parent
GAME = ROOT / "game"
OUT_DIR = GAME / "assets" / "fonts"
BASE_URL = "https://raw.githubusercontent.com/google/fonts/main/ofl"
SOURCES = {
    "LXGWWenKaiTC-Regular.ttf": f"{BASE_URL}/lxgwwenkaitc/LXGWWenKaiTC-Regular.ttf",
    "LXGWWenKaiTC-Bold.ttf": f"{BASE_URL}/lxgwwenkaitc/LXGWWenKaiTC-Bold.ttf",
    "CactusClassicalSerif-Regular.ttf": f"{BASE_URL}/cactusclassicalserif/CactusClassicalSerif-Regular.ttf",
    "OFL-LXGWWenKaiTC.txt": f"{BASE_URL}/lxgwwenkaitc/OFL.txt",
    "OFL-CactusClassicalSerif.txt": f"{BASE_URL}/cactusclassicalserif/OFL.txt",
}
OUTPUTS = {
    "LXGWWenKaiTC-Regular.ttf": "BookKai-Regular.ttf",
    "LXGWWenKaiTC-Bold.ttf": "BookKai-Bold.ttf",
    "CactusClassicalSerif-Regular.ttf": "BookSerif.ttf",
}
EXTRA = (
    "".join(chr(c) for c in range(0x20, 0x7F))
    + "，。、！？：；「」『』（）《》〈〉【】—…‧·＋－×÷％＝～／＼｜"
    + "←→↑↓↔⇄○●◎◆◇■□▲△▼▽★☆♥♦♣♠✦✧"
    + "０１２３４５６７８９"
    + "一二三四五六七八九十百千萬零"
)


def collect_text() -> str:
    chars = set(EXTRA)
    for pattern in ("**/*.gd", "**/*.json", "**/*.tscn", "**/*.cfg"):
        for path in GAME.glob(pattern):
            if ".godot" in path.parts:
                continue
            chars.update(path.read_text(encoding="utf-8"))
    chars.update((ROOT / "docs" / "rules.md").read_text(encoding="utf-8"))
    return "".join(sorted(c for c in chars if c.isprintable() or c == " "))


def fetch(src_dir: Path) -> None:
    src_dir.mkdir(parents=True, exist_ok=True)
    for name, url in SOURCES.items():
        target = src_dir / name
        if target.exists():
            continue
        print(f"下載 {name} …")
        urllib.request.urlretrieve(url, target)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--src", type=Path, default=Path.home() / ".cache" / "cards_of_magic_fonts")
    args = parser.parse_args()
    fetch(args.src)
    text = collect_text()
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    for src_name, out_name in OUTPUTS.items():
        font = TTFont(args.src / src_name)
        missing = [c for c in text if ord(c) not in font.getBestCmap()]
        if missing:
            print(f"  {src_name} 沒有這些字，遊戲中請避免使用：{' '.join(missing)}")
        options = subset.Options()
        options.layout_features = ["*"]
        options.name_IDs = ["*"]
        options.notdef_outline = True
        subsetter = subset.Subsetter(options)
        subsetter.populate(text=text)
        subsetter.subset(font)
        out = OUT_DIR / out_name
        font.save(out)
        print(f"{out.relative_to(ROOT)}：{len(text)} 字，{out.stat().st_size // 1024} KB")
    for name in SOURCES:
        if name.endswith(".txt"):
            (OUT_DIR / name).write_bytes((args.src / name).read_bytes())
    return 0


if __name__ == "__main__":
    sys.exit(main())
