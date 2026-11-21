#!/usr/bin/env python3
"""
preflight.py — 推代码之前的自检

用法（在仓库根目录）：
    python3 scripts/preflight.py
    python3 scripts/preflight.py --quiet   # 只打印问题

检查项：
  1. 乱码 / 非法编码（中文被转成 GBK/Big5 的典型特征）
  2. 字符串未闭合（跨行漏写引号）
  3. 括号不平衡
  4. Swift 文件是否都登记进了 project.pbxproj
  5. 换行符（CRLF）
  6. 类型重名（编译会报 invalid redeclaration）

任何一项 FAIL 都会以非 0 退出，适合放进 git hook 或 CI。
"""

import glob
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SWIFT_DIR = os.path.join(ROOT, "ios-code")
PBX = os.path.join(ROOT, "LetGoRunPet.xcodeproj", "project.pbxproj")

# 中文被错误转码后常见的码位：半角片假名区 + 少量高频乱码汉字
MOJIBAKE_CODEPOINTS = set(range(0xFF61, 0xFFA0)) | {
    0x7A36, 0x8373, 0x83A0, 0x8757, 0x8708, 0x8ACC,
    0x90E2, 0x8B3E, 0x9058, 0x698A, 0x8C55, 0x905F,
    0xFFFD,
}


def swift_files():
    return sorted(glob.glob(os.path.join(SWIFT_DIR, "*.swift")))


def read(path):
    with open(path, "rb") as f:
        return f.read().decode("utf-8", errors="replace")


def check_mojibake(files):
    bad = []
    for path in files:
        for no, line in enumerate(read(path).splitlines(), 1):
            if any(ord(ch) in MOJIBAKE_CODEPOINTS for ch in line):
                bad.append((path, no, line.strip()[:70]))
    return bad


def check_strings(files):
    """简易词法：找出跨行未闭合的字符串字面量"""
    bad = []
    for path in files:
        src = read(path)
        i, n, line = 0, len(src), 1
        in_str = in_block = in_comment = False
        start = 0
        while i < n:
            c = src[i]
            nxt = src[i + 1] if i + 1 < n else ""
            if c == "\n":
                if in_comment:
                    in_comment = False
                line += 1
                if in_str:
                    bad.append((path, start, "字符串跨行未闭合"))
                    in_str = False
                i += 1
                continue
            if in_comment:
                i += 1
                continue
            if in_block:
                if c == "*" and nxt == "/":
                    in_block = False
                    i += 2
                    continue
                i += 1
                continue
            if not in_str:
                if c == "/" and nxt == "/":
                    in_comment = True
                    i += 2
                    continue
                if c == "/" and nxt == "*":
                    in_block = True
                    i += 2
                    continue
                if c == '"':
                    in_str = True
                    start = line
                    i += 1
                    continue
                i += 1
                continue
            if c == "\\":
                i += 2
                continue
            if c == '"':
                in_str = False
                i += 1
                continue
            i += 1
        if in_str:
            bad.append((path, start, "文件末尾字符串仍未闭合"))
    return bad


def check_brackets(files):
    bad = []
    for path in files:
        src = read(path)
        for open_ch, close_ch in (("{", "}"), ("(", ")"), ("[", "]")):
            if src.count(open_ch) != src.count(close_ch):
                bad.append((path, 0,
                            f"{open_ch}{close_ch} 不平衡："
                            f"{src.count(open_ch)} vs {src.count(close_ch)}"))
    return bad


def check_registration(files):
    if not os.path.exists(PBX):
        return [(PBX, 0, "找不到 project.pbxproj")]
    pbx = read(PBX)
    bad = []
    for path in files:
        name = os.path.basename(path)
        if f"{name} in Sources" not in pbx:
            bad.append((path, 0, "没有登记进 project.pbxproj（不会参与编译）"))
    return bad


def check_crlf(files):
    bad = []
    for path in files:
        with open(path, "rb") as f:
            raw = f.read()
        if b"\r\n" in raw:
            bad.append((path, 0, "含 CRLF 换行（仓库统一 LF）"))
    return bad


TYPE_RE = re.compile(r"^(?:public |private |fileprivate |internal )?"
                     r"(?:final |open )?(?:struct|class|enum|protocol) "
                     r"([A-Za-z_][A-Za-z0-9_]*)", re.M)


def check_duplicate_types(files):
    seen = {}
    bad = []
    for path in files:
        for name in TYPE_RE.findall(read(path)):
            if name in seen and seen[name] != path:
                bad.append((path, 0,
                            f"类型名 {name} 与 {os.path.basename(seen[name])} 重复"))
            seen.setdefault(name, path)
    return bad


CHECKS = [
    ("乱码 / 非法编码", check_mojibake),
    ("字符串闭合", check_strings),
    ("括号平衡", check_brackets),
    ("工程登记", check_registration),
    ("换行符", check_crlf),
    ("类型重名", check_duplicate_types),
]


def main():
    quiet = "--quiet" in sys.argv
    files = swift_files()
    if not files:
        print("✗ 没有找到 ios-code/*.swift，确认在仓库根目录运行")
        return 2

    total = 0
    print(f"preflight — 检查 {len(files)} 个 Swift 文件\n")
    for title, fn in CHECKS:
        problems = fn(files)
        if problems:
            total += len(problems)
            print(f"  ✗ {title}（{len(problems)} 处）")
            for path, line, msg in problems[:10]:
                rel = os.path.relpath(path, ROOT)
                where = f"{rel}:{line}" if line else rel
                print(f"      {where}  {msg}")
            if len(problems) > 10:
                print(f"      …还有 {len(problems) - 10} 处")
        elif not quiet:
            print(f"  ✓ {title}")

    print()
    if total:
        print(f"✗ 共 {total} 个问题，先修再推。")
        return 1
    print("✓ 全部通过，可以提交 / 推送。")
    return 0


if __name__ == "__main__":
    sys.exit(main())
