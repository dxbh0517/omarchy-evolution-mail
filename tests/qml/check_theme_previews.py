#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""Format.THEME_PREVIEWS copies three colours per palette from S4's CSS.

usage: check_theme_previews.py plugin/Format.js data/themes
Exit 1 when any preview drifted from its data/themes/<name>.css token.
"""
import pathlib
import re
import sys

js = pathlib.Path(sys.argv[1]).read_text()
themes = pathlib.Path(sys.argv[2])
rows = re.findall(r'(\w+):\s*\{[^}]*bg: "(#\w+)", fg: "(#\w+)", accent: "(#\w+)"', js)
if len(rows) != 4:
    sys.exit(f"expected 4 previews in {sys.argv[1]}, found {len(rows)}")
bad = False
for name, bg, fg, accent in rows:
    css = (themes / f"{name}.css").read_text()
    for token, value in (("dx_window_bg", bg), ("dx_text", fg), ("dx_accent", accent)):
        m = re.search(rf"@define-color {token} (#[0-9a-fA-F]+);", css)
        if not m or m.group(1).lower() != value:
            print(f"{name}: {token} is {m and m.group(1)}, Format.js has {value}")
            bad = True
sys.exit(1 if bad else 0)
