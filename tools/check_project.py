#!/usr/bin/env python3
"""静态自检：pbxproj 文件引用/结构、Swift 括号配平、资源、Info.plist 关键字段。"""
import os
import re
import sys
from collections import Counter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
APP = "DouDouMusic"
WIDGET = "DouDouMusicWidget"
SRC = os.path.join(ROOT, APP)
WSRC = os.path.join(ROOT, WIDGET)
PBX = os.path.join(ROOT, APP + ".xcodeproj", "project.pbxproj")


def check_swift(rel, path, errors):
    src = open(path, encoding="utf-8").read()
    stripped = re.sub(r'"""[\s\S]*?"""', '""', src)
    stripped = re.sub(r'"(?:\\.|[^"\\\n])*"', '""', stripped)
    stripped = re.sub(r"//[^\n]*", "", stripped)
    if stripped.count("{") != stripped.count("}") or stripped.count("(") != stripped.count(")"):
        errors.append(f"unbalanced swift: {rel} {{={stripped.count('{')} }}={stripped.count('}')} (={stripped.count('(')} )={stripped.count(')')}")
    return src


def main():
    errors = []
    pbx = open(PBX, encoding="utf-8").read()
    print("pbx chars:", len(pbx))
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
        errors.append(f"missing fileRefs: {missing_ref}")

    swift_files = []
    for base, relroot in ((SRC, ""), (WSRC, WIDGET + "/")):
        for dp, dn, fn in os.walk(base):
            for f in fn:
                if f.endswith(".swift"):
                    swift_files.append(relroot + os.path.relpath(os.path.join(dp, f), base).replace("\\", "/"))
    total_lines = 0
    for rel in swift_files:
        base = SRC if not rel.startswith(WIDGET + "/") else WSRC
        path = os.path.join(base, rel[len(WIDGET) + 1:] if rel.startswith(WIDGET + "/") else rel)
        src = check_swift(rel, path, errors)
        total_lines += src.count("\n")
        if f'path = "{os.path.basename(rel)}"' not in pbx:
            errors.append(f"swift file not referenced in pbxproj: {rel}")
    print("swift files:", len(swift_files), "lines:", total_lines)

    for rel in [
        "Info.plist",
        "Assets.xcassets/Contents.json",
        "Assets.xcassets/AppIcon.appiconset/Contents.json",
        "Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png",
        "Assets.xcassets/AccentColor.colorset/Contents.json",
    ]:
        if not os.path.exists(os.path.join(SRC, rel)):
            errors.append(f"missing resource: {rel}")
    for rel in ["Info.plist", "DouDouMusicWidgetBundle.swift", "NowPlayingLiveActivityWidget.swift"]:
        if not os.path.exists(os.path.join(WSRC, rel)):
            errors.append(f"missing widget file: {rel}")

    plist = open(os.path.join(SRC, "Info.plist"), encoding="utf-8").read()
    for key in ["UIBackgroundModes", "NSAppTransportSecurity", "CFBundleDisplayName", "UILaunchScreen",
                "CFBundleURLTypes", "doudoumusic", "NSSupportsLiveActivities"]:
        if key not in plist:
            errors.append(f"Info.plist missing {key}")

    wplist = open(os.path.join(WSRC, "Info.plist"), encoding="utf-8").read()
    for key in ["NSExtension", "com.apple.widgetkit-extension", "CFBundlePackageType", "XPC!"]:
        if key not in wplist:
            errors.append(f"Widget Info.plist missing {key}")

    # Widget 扩展需要第二个 native target、嵌入阶段、依赖
    for key in ["PBXTargetDependency", "PBXCopyFilesBuildPhase", "Embed Foundation Extensions", "com.apple.product-type.app-extension"]:
        if key not in pbx:
            errors.append(f"pbxproj missing {key}")

    # 每个 widget swift 文件都要被编译：检查 NowPlayingAttributes 同时出现在 app 和 widget 的 Sources 计数
    print("dataset shared:", pbx.count("NowPlayingAttributes.swift"))
    if pbx.count("NowPlayingAttributes.swift") < 4:
        errors.append("NowPlayingAttributes.swift should be referenced by both targets")

    if errors:
        print("FAILED:")
        for e in errors:
            print(" -", e)
        sys.exit(1)
    print("ALL CHECKS PASSED")


if __name__ == "__main__":
    main()
