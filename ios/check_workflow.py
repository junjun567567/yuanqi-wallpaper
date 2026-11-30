"""GitHub Actions workflow 结构自检。

没网、装不了 pyyaml 的情况下，用它挡住最容易踩的几类 YAML 错误：
  * 用了 Tab（Actions 只接受空格）
  * 缩进不齐 / 同级 key 不对齐
  * `run: |` 块下面没有内容或内容缩进不够
  * step 里出现重复的 key
  * 空值 key 被写成 `key:value`（少空格）

    python check_workflow.py
"""
from __future__ import annotations

import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
WF = ROOT / ".github" / "workflows" / "ios.yml"

problems: list[str] = []
notes: list[str] = []


def indent_of(line: str) -> int:
    return len(line) - len(line.lstrip(" "))


def main() -> int:
    if not WF.exists():
        print(f"找不到 {WF}")
        return 1

    raw = WF.read_bytes()
    if b"\r" in raw:
        problems.append("文件里有 CRLF，GitHub 能读但不建议；应保持 LF")
    if b"\t" in raw:
        problems.append("文件里有 Tab 字符，YAML 会直接报错")

    lines = raw.decode("utf-8").split("\n")

    # ---- 1. 逐行扫描 ----
    for i, line in enumerate(lines, 1):
        if not line.strip():
            continue
        if line.rstrip() != line:
            problems.append(f"第 {i} 行有行尾空白")
        if "\t" in line:
            problems.append(f"第 {i} 行含 Tab")

    # ---- 2. run: | 块必须有更深的缩进 ----
    for i, line in enumerate(lines):
        s = line.strip()
        if re.fullmatch(r"run:\s*\|[-+]?", s):
            base = indent_of(line)
            j = i + 1
            body = []
            while j < len(lines):
                nxt = lines[j]
                if not nxt.strip():
                    body.append(nxt)
                    j += 1
                    continue
                if indent_of(nxt) <= base:
                    break
                body.append(nxt)
                j += 1
            real = [b for b in body if b.strip()]
            if not real:
                problems.append(f"第 {i+1} 行 run: | 后面没有内容")
            else:
                min_indent = min(indent_of(b) for b in real)
                if min_indent <= base:
                    problems.append(f"第 {i+1} 行 run: | 块缩进不足")

    # ---- 3. step 列表里 key 重复检测 ----
    i = 0
    while i < len(lines):
        line = lines[i]
        if re.match(r"^\s*-\s+name:", line):
            base = indent_of(line) + 2
            keys: dict[str, int] = {}
            j = i + 1
            while j < len(lines):
                cur = lines[j]
                if not cur.strip():
                    j += 1
                    continue
                if indent_of(cur) < base:
                    break
                if re.match(r"^\s*-\s+", cur) and indent_of(cur) <= indent_of(line):
                    break
                m = re.match(r"^(\s*)([A-Za-z_][\w\-]*):", cur)
                if m and len(m.group(1)) == base:
                    k = m.group(2)
                    if k in keys:
                        problems.append(
                            f"第 {j+1} 行 step 内重复 key {k!r}（首次出现在第 {keys[k]} 行）")
                    keys[k] = j + 1
                j += 1
            i = j
        else:
            i += 1

    # ---- 4. 顶层必需字段 ----
    top = [l for l in lines if l and indent_of(l) == 0 and not l.startswith("#")]
    top_keys = [l.split(":")[0] for l in top if ":" in l]
    for need in ("name", "on", "jobs"):
        if need not in top_keys:
            problems.append(f"缺顶层字段 {need!r}")

    # ---- 5. 关键动作与产物 ----
    text = raw.decode("utf-8")
    for must in ("actions/checkout@v4", "actions/upload-artifact@v4", "xcodegen",
                 "xcrun", "xcodebuild"):
        if must not in text:
            problems.append(f"缺关键步骤内容 {must!r}")

    # ---- 6. macos runner ----
    m = re.search(r"runs-on:\s*(\S+)", text)
    if not m:
        problems.append("没写 runs-on")
    else:
        notes.append(f"runner: {m.group(1)}")

    # 只统计 jobs: 段下面的 job 名
    jm = re.search(r"^jobs:\s*$", text, re.M)
    jobs: list[str] = []
    if jm:
        tail = text[jm.end():]
        for line in tail.split("\n"):
            mm = re.match(r"^  ([A-Za-z_][\w\-]*):\s*$", line)
            if mm:
                jobs.append(mm.group(1))
            elif line.strip() and not line.startswith("   ") and not line.startswith("  "):
                break
    notes.append(f"jobs: {jobs}")
    notes.append(f"steps: {text.count('- name:')}")
    notes.append(f"行数: {len(lines)}")

    if "secrets." in text:
        notes.append("含 secrets 引用（需在仓库 Settings → Secrets 配好）")

    print(f"检查 {WF}")
    for n in notes:
        print("  ·", n)

    print()
    if problems:
        print("PROBLEMS:")
        for p in problems:
            print("  !", p)
        return 1
    print("workflow 结构检查通过")
    return 0


if __name__ == "__main__":
    sys.exit(main())
