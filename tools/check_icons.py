#!/usr/bin/env python3
"""Safety net: verifies every Coolicons SVG path in lib/ui/kit.dart exists in assets/icons/
and confirms zero leftover iconsax references in lib/."""
import pathlib
import re
import sys

icons_dir = pathlib.Path("assets/icons")
kit = pathlib.Path("lib/ui/kit.dart")
src = kit.read_text(encoding="utf-8")

paths = sorted(set(re.findall(r"'(assets/icons/[a-zA-Z0-9_.-]+\.svg)'", src)))
missing = [p for p in paths if not pathlib.Path(p).exists()]

leftover = []
for f in pathlib.Path("lib").rglob("*.dart"):
    txt = f.read_text(encoding="utf-8", errors="ignore")
    if "iconsax" in txt.lower():
        leftover.append(str(f))

if missing or leftover:
    if missing:
        print("check_icons: missing SVG assets:", missing)
    if leftover:
        print("check_icons: leftover iconsax references:", leftover)
    sys.exit(1)

svg_count = len(list(icons_dir.glob("*.svg"))) if icons_dir.exists() else 0
print(f"check_icons: {len(paths)} Ic SVG constants verified against {svg_count} Coolicons SVGs.")
