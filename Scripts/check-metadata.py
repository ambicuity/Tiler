#!/usr/bin/env python3
"""Checks the App Store listing text against Apple's limits and basic search hygiene."""
import pathlib
import re
import sys

LIMITS = {"name": 30, "subtitle": 30, "keywords": 100, "promotional_text": 170, "description": 4000, "review_notes": 4000}
folder = pathlib.Path(__file__).resolve().parent.parent / "AppStore/metadata/en-US"
text = {key: (folder / f"{key}.txt").read_text().strip() for key in LIMITS}
problems = [f"{k}: {len(text[k])} of {limit}" for k, limit in LIMITS.items() if len(text[k]) > limit]
keywords = text["keywords"].split(",")
indexed = set(re.findall(r"[a-z]+", (text["name"] + " " + text["subtitle"]).lower()))
problems += [f"keyword already in the name or subtitle: {k}" for k in keywords if k in indexed]
problems += [f"keyword repeated: {k}" for k in set(keywords) if keywords.count(k) > 1]
if " " in text["keywords"]:
    problems.append("keywords: remove spaces")
for key, limit in LIMITS.items():
    print(f"{key:17}{len(text[key]):5} / {limit}")
sys.exit("\n".join(problems) if problems else 0)
