"""Swift 源文件粗检：括号/引号平衡、常见 iOS 版本 API 越界、TODO 残留。

没有 Mac 时这是最低成本的防呆——语法层面的低级错（括号没配平、
用了 iOS 17 才有的 API 却把 deploymentTarget 设成 16）能提前发现。

    python lint_swift.py
"""
from __future__ import annotations

import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent
DEPLOY_TARGET = 16.0

# iOS 16 上不存在的 API（出现在代码里就会编译失败或运行崩溃）
TOO_NEW = {
    ".snappy(": "iOS 17",
    "ContentUnavailableView": "iOS 17",
    "Observable()": "iOS 17",
    "@Observable": "iOS 17",
    ".scrollTargetBehavior": "iOS 17",
    ".symbolEffect": "iOS 17",
    ".topBarTrailing": "iOS 17",
    ".topBarLeading": "iOS 17",
    ".containerRelativeFrame": "iOS 17",
    "onChange(of: url) { _, ": "iOS 17 双参数写法",
    ".sensoryFeedback": "iOS 17",
    ".fontDesign": "iOS 16.1",
    "AVPlayerLayer": "需要 AVFoundation 显式 import",
}

problems: list[str] = []


def strip_noise(src: str) -> str:
    """去掉注释和字符串内容，避免误判括号。"""
    out = []
    i = 0
    n = len(src)
    while i < n:
        c = src[i]
        if c == "/" and i + 1 < n and src[i + 1] == "/":
            while i < n and src[i] != "\n":
                i += 1
        elif c == "/" and i + 1 < n and src[i + 1] == "*":
            i += 2
            while i + 1 < n and not (src[i] == "*" and src[i + 1] == "/"):
                i += 1
            i += 2
        elif c == '"':
            # 三引号
            if src[i:i + 3] == '"""':
                i += 3
                while i + 2 < n and src[i:i + 3] != '"""':
                    i += 1
                i += 3
            else:
                i += 1
                while i < n:
                    if src[i] == "\\":
                        i += 2
                        continue
                    if src[i] == '"':
                        i += 1
                        break
                    i += 1
        else:
            out.append(c)
            i += 1
    return "".join(out)


def check_balance(path: pathlib.Path, src: str) -> None:
    code = strip_noise(src)
    pairs = {"(": ")", "[": "]", "{": "}"}
    stack: list[tuple[str, int]] = []
    line = 1
    for ch in code:
        if ch == "\n":
            line += 1
        elif ch in pairs:
            stack.append((ch, line))
        elif ch in pairs.values():
            if not stack:
                problems.append(f"{path.name}:{line} 多余的 {ch!r}")
                return
            opener, oline = stack.pop()
            if pairs[opener] != ch:
                problems.append(f"{path.name}:{line} {opener!r}(第{oline}行) 与 {ch!r} 不匹配")
                return
    for opener, oline in stack:
        problems.append(f"{path.name}:{oline} 未闭合的 {opener!r}")


def check_api(path: pathlib.Path, src: str) -> None:
    for token, since in TOO_NEW.items():
        if token in src:
            # onChange 双参数写法是唯一允许的例外之一，但要确认文件里没用
            problems.append(f"{path.name} 用了 {token!r}（{since}，工程 target 是 iOS {DEPLOY_TARGET}）")


def check_section(path: pathlib.Path, src: str) -> None:
    if path.parent.name == "Core":
        for bad in ("import UIKit", "import SwiftUI", "import Photos", "import AVKit"):
            if bad in src:
                problems.append(f"{path.name} 在 Core/ 里 {bad}，SwiftPM 测试会挂")


def main() -> int:
    files = sorted(ROOT.rglob("*.swift"))
    files = [f for f in files if ".build" not in str(f)]
    for f in files:
        src = f.read_text(encoding="utf-8")
        check_balance(f, src)
        check_api(f, src)
        check_section(f, src)
        if "TODO" in src or "FIXME" in src:
            problems.append(f"{f.name} 残留 TODO/FIXME")

    print(f"checked {len(files)} swift files")
    for f in files:
        print("  -", f.relative_to(ROOT))

    plist = ROOT / "YuanqiWallpaper/Info.plist"
    if plist.exists():
        txt = plist.read_text(encoding="utf-8")
        if "NSPhotoLibraryAddUsageDescription" not in txt:
            problems.append("Info.plist 缺 NSPhotoLibraryAddUsageDescription")
    else:
        problems.append("缺 Info.plist")

    for asset in ("Assets.xcassets/AppIcon.appiconset/Contents.json",
                  "Assets.xcassets/AccentColor.colorset/Contents.json"):
        p = ROOT / "YuanqiWallpaper" / asset
        if not p.exists():
            problems.append(f"缺 {asset}")

    icon = ROOT / "YuanqiWallpaper/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
    if not icon.exists():
        problems.append("缺 AppIcon.png（跑 make_icon.py）")

    print()
    if problems:
        print("PROBLEMS:")
        for p in problems:
            print("  !", p)
        return 1
    print("no issues found")
    return 0


if __name__ == "__main__":
    sys.exit(main())
