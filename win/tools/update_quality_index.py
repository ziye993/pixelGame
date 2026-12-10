"""Refresh the road map's evidence links from the numbered implementation reports."""

import argparse
from collections import defaultdict
from pathlib import Path
import re


DOCS = Path(__file__).resolve().parents[1] / "docs"
INDEX = DOCS / "pixdog-quality/05-global-backlog.md"
ITEM = re.compile(r"^\| \d{3} \| \[(PD-[A-Z]+-\d{3})\]")
MENTION = re.compile(r"PD-([A-Z]+)-(\d{3})((?:[／/]\d{3})*)")
HEADER = "| Global order | ID | Item | Planned batch |"
RULE = "| ---: | --- | --- | --- |"


def references():
    by_item = defaultdict(list)
    for report in sorted(DOCS.glob("*-PIXDOG-QUALITY-WAVE-*.md")):
        wave = int(report.stem.rsplit("-", 1)[-1])
        mentioned = set()
        for line in report.read_text(encoding="utf-8-sig").splitlines():
            if not line.startswith("- **"):
                continue
            title = line.split("**", 2)[1]
            for module, number, rest in MENTION.findall(title):
                for item in [number, *re.findall(r"\d{3}", rest)]:
                    mentioned.add(f"PD-{module}-{item}")
        for item in mentioned:
            by_item[item].append(f"[{wave}](../{report.name})")
    return by_item


def refresh(text):
    evidence = references()
    seen = set()
    lines = []
    for line in text.splitlines():
        match = ITEM.match(line)
        if match:
            item = match.group(1)
            if item in seen:
                raise ValueError(f"Duplicate road map item: {item}")
            seen.add(item)
            cells = line.split("|")[1:5]
            entries = " · ".join(evidence.get(item, [])) or "—"
            line = "|" + "|".join(cells) + f"| {entries} |"
        elif line.startswith(HEADER):
            line = HEADER + " Implementation record |"
        elif line.startswith(RULE):
            line = RULE + " --- |"
        lines.append(line)
    unknown = evidence.keys() - seen
    if unknown:
        raise ValueError(f"Unknown road map items in implementation reports: {', '.join(sorted(unknown))}")
    if not seen:
        raise ValueError("The road map has no indexed items")
    return "\n".join(lines) + "\n", len(evidence), len(seen)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Check the existing links without writing.")
    args = parser.parse_args()
    text = INDEX.read_text(encoding="utf-8-sig")
    refreshed, linked, total = refresh(text)
    print(f"{linked}/{total} road map items have linked implementation reports")
    if args.check and refreshed != text:
        parser.exit(1, "Implementation links need updating.\n")
    if not args.check and refreshed != text:
        INDEX.write_text(refreshed, encoding="utf-8")


if __name__ == "__main__":
    main()
