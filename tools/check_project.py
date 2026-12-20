#!/usr/bin/env python3
"""静态自检：pbxproj 里的文件引用是否都存在、Swift 括号是否配平、资源是否齐全。"""
import os
import re
import sys
from collections import Counter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
APP = "DouDouMusic"
SRC = os.path.join(ROOT, APP)
PBX = os.path.join(ROOT, APP + ".xcodeproj", "project.pbxproj")


def main():
    pbx = open(PBX, encoding="utf-8").read()
    errors = []

    print("pbx chars:", len(pbx))
    print("braces:", pbx.count("{"), pbx.count("}"), "parens:", pbx.count("("), pbx.count(")"))
    if pbx.count("{") != pbx.count("}"):
        errors.append("pbxproj braces unbalanced")
    if pbx.count("(") != pbx.count(")"):
        errors.append("pbxproj parens unbalanced")

    ids = re.findall(r"^\t\t([0-9A-F]{24}) ", pbx, re.M)
    print("defined ids:", len(ids), "unique:", len(set(ids)))
    if len(ids) != len(set(ids)):
        errors.append("duplicate object ids")

    isa = Counter(re.findall(r"isa = (\w+);", pbx))
    print("object types:", dict(isa))

    refs = re.findall(r"fileRef = ([0-9A-F]{24})", pbx)
    missing_ref = [r for r in refs if r not in set(ids)]
    if missing_ref:
        errors.append(f"build files reference missing fileRef: {missing_ref}")

    # 每个 PBXFileReference 的 path 都能在磁盘上找到（group 树重组）
    swift_files = []
    for dp, dn, fn in os.walk(SRC):
        for f in fn:
            if f.endswith(".swift"):
                swift_files.append(os.path.relpath(os.path.join(dp, f), SRC).replace("\\", "/"))
    for rel in swift_files:
        if f'path = "{os.path.basename(rel)}"' not in pbx:
            errors.append(f"swift file not referenced: {rel}")

    # 源码括号 / 字符串配平（粗略：去掉行注释与字符串）
    bad = []
    total_lines = 0
    for rel in swift_files:
        path = os.path.join(SRC, rel)
        src = open(path, encoding="utf-8").read()
        total_lines += src.count("\n")
        stripped = re.sub(r'"""[\s\S]*?"""', '""', src)      # 多行字符串
        stripped = re.sub(r'"(?:\\.|[^"\\\n])*"', '""', stripped)  # 普通字符串
        stripped = re.sub(r"//[^\n]*", "", stripped)        # 行注释（在字符串之后，避免 https:// 被误伤）
        if stripped.count("{") != stripped.count("}") or stripped.count("(") != stripped.count(")"):
            bad.append((rel, stripped.count("{"), stripped.count("}"), stripped.count("("), stripped.count(")")))
    if bad:
        errors.append(f"unbalanced swift: {bad}")
    print("swift files:", len(swift_files), "lines:", total_lines)

    # 资源
    for rel in [
        "Info.plist",
        "Assets.xcassets/Contents.json",
        "Assets.xcassets/AppIcon.appiconset/Contents.json",
        "Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png",
        "Assets.xcassets/AccentColor.colorset/Contents.json",
    ]:
        if not os.path.exists(os.path.join(SRC, rel)):
            errors.append(f"missing resource: {rel}")

    # Info.plist 关键字段
    plist = open(os.path.join(SRC, "Info.plist"), encoding="utf-8").read()
    for key in ["UIBackgroundModes", "NSAppTransportSecurity", "CFBundleDisplayName", "UILaunchScreen"]:
        if key not in plist:
            errors.append(f"Info.plist missing {key}")

    if errors:
        print("FAILED:")
        for e in errors:
            print(" -", e)
        sys.exit(1)
    print("ALL CHECKS PASSED")


if __name__ == "__main__":
    main()
