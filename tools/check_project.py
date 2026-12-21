#!/usr/bin/env python3
"""静态自检：pbxproj 结构、Swift 括号配平、资源、Info.plist 关键字段。"""
import os
import re
import sys
from collections import Counter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
APP = "DouDouMusic"
SRC = os.path.join(ROOT, APP)
PBX = os.path.join(ROOT, APP + ".xcodeproj", "project.pbxproj")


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
    print("object types:", dict(Counter(re.findall(r"isa = (\w+);", pbx))))

    refs = re.findall(r"fileRef = ([0-9A-F]{24})", pbx)
    missing_ref = [r for r in refs if r not in set(ids)]
    if missing_ref:
        errors.append(f"missing fileRefs: {missing_ref}")

    swift_files = []
    for dp, dn, fn in os.walk(SRC):
        for f in fn:
            if f.endswith(".swift"):
                swift_files.append(os.path.relpath(os.path.join(dp, f), SRC).replace("\\", "/"))
    total_lines = 0
    for rel in swift_files:
        path = os.path.join(SRC, rel)
        src = open(path, encoding="utf-8").read()
        stripped = re.sub(r'"""[\s\S]*?"""', '""', src)
        stripped = re.sub(r'"(?:\\.|[^"\\\n])*"', '""', stripped)
        stripped = re.sub(r"//[^\n]*", "", stripped)
        if stripped.count("{") != stripped.count("}") or stripped.count("(") != stripped.count(")"):
            errors.append(f"unbalanced swift: {rel}")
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

    plist = open(os.path.join(SRC, "Info.plist"), encoding="utf-8").read()
    for key in ["UIBackgroundModes", "NSAppTransportSecurity", "CFBundleDisplayName", "UILaunchScreen"]:
        if key not in plist:
            errors.append(f"Info.plist missing {key}")
    for forbidden in ["NSSupportsLiveActivities"]:
        if forbidden in plist:
            errors.append(f"Info.plist should be cleaned of {forbidden}")
    for required in ["CFBundleURLTypes", "doudoumusic"]:
        if required not in plist:
            errors.append(f"Info.plist missing {required}")
    for required in ["CPTemplateApplicationSceneSessionRoleApplication", "CPTemplateApplicationScene", "CarPlaySceneDelegate"]:
        if required not in plist:
            errors.append(f"Info.plist missing CarPlay key {required}")
    ent = os.path.join(SRC, "DouDouMusic.entitlements")
    if not os.path.exists(ent):
        errors.append("missing DouDouMusic.entitlements")
    elif "com.apple.developer.carplay-audio" not in open(ent, encoding="utf-8").read():
        errors.append("entitlements missing com.apple.developer.carplay-audio")

    if "com.apple.product-type.app-extension" in pbx:
        errors.append("widget extension target should be removed")

    if errors:
        print("FAILED:")
        for e in errors:
            print(" -", e)
        sys.exit(1)
    print("ALL CHECKS PASSED")


if __name__ == "__main__":
    main()
