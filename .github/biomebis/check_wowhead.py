"""Compare the shipped catalog against the tables in Wowhead's Forever guide."""

import argparse
import difflib
from collections import defaultdict
from dataclasses import dataclass
from html.parser import HTMLParser
import json
import os
from pathlib import Path
import re
from urllib.parse import unquote
from urllib.request import Request, urlopen


URL = "https://www.wowhead.com/forever/guide/biomes-overview-guide"
CATALOG = Path(__file__).resolve().parents[2] / "BiomeBiS" / "WowheadData.lua"
SECTION_SUFFIX = " in WoW: Forever"
EXPECTED_BIOMES = {
    "Forest and Grassland", "Marsh and Swamp", "Wasteland", "Desert", "Snowy",
    "Mountainous", "Haunted", "Cavernous or Underground", "Stronghold or City", "Volcanic",
}
CLASS_ONLY = re.compile(r"(Druid|Hunter|Mage|Paladin|Priest|Rogue|Shaman|Warlock|Warrior) only", re.I)


@dataclass(frozen=True)
class GuideItem:
    name: str
    item_level: int | None
    required_level: int | None
    required_class: str | None
    condition: str


class GuideTables(HTMLParser):
    def __init__(self):
        super().__init__()
        self.tables = defaultdict(list)
        self.heading = ""
        self.heading_parts = None
        self.table = None
        self.row = None
        self.parts = None
        self.link = None
        self.item = None

    def handle_starttag(self, tag, attrs):
        if tag in ("h2", "h3"):
            self.heading_parts = []
        if tag == "table":
            self.table = []
        if tag == "tr" and self.table is not None:
            self.row = []
        if tag in ("td", "th") and self.row is not None:
            self.parts, self.item = [], None
        if tag == "br" and self.parts is not None:
            self.parts.append("\n")
        if tag == "a" and self.parts is not None:
            href = unquote(dict(attrs).get("href", ""))
            match = re.search(r"(?:^|/)item=(\d+)(?:[/?#]|$)", href)
            if match:
                self.link = (int(match[1]), [])

    def handle_data(self, data):
        if self.heading_parts is not None:
            self.heading_parts.append(data)
        if self.parts is not None:
            self.parts.append(data)
        if self.link is not None:
            self.link[1].append(data)

    def handle_endtag(self, tag):
        if tag in ("h2", "h3") and self.heading_parts is not None:
            self.heading = " ".join("".join(self.heading_parts).split())
            self.heading_parts = None
        if tag == "a" and self.link is not None:
            if self.item is not None:
                raise ValueError("Multiple item links in an item cell")
            self.item = (self.link[0], " ".join("".join(self.link[1]).split()))
            self.link = None
        if tag in ("td", "th") and self.parts is not None:
            self.row.append(("".join(self.parts).strip(), self.item))
            self.parts = None
        if tag == "tr" and self.row is not None:
            self.table.append(self.row)
            self.row = None
        if tag == "table" and self.table:
            self.tables[self.heading].append(self.table)
            self.table = None


def area_name(text):
    return re.sub(r"\s+\([^()]+\)$", "", text.strip())


def parse_level(text):
    return int(text) if text.isdecimal() else None


def items_from(table, condition_column):
    headers = [cell[0] for cell in table[0]]
    if headers[:1] != ["Item"] or condition_column not in headers:
        raise ValueError(f"Unexpected item columns for {condition_column}")
    condition_index = headers.index(condition_column)
    item_level_index = headers.index("Item Level")
    required_level_index = headers.index("Required Level")
    items = {}
    for row in table[1:]:
        if len(row) != len(headers) or not row[0][1] or not row[0][1][1]:
            raise ValueError(f"An item row in {condition_column} could not be read")
        item_id, name = row[0][1]
        if item_id in items:
            raise ValueError(f"Duplicate item {item_id} in one Wowhead table")
        class_match = CLASS_ONLY.fullmatch(row[0][0].removeprefix(name).strip())
        items[item_id] = GuideItem(
            name,
            parse_level(row[item_level_index][0]),
            parse_level(row[required_level_index][0]),
            class_match[1].upper() if class_match else None,
            row[condition_index][0],
        )
    return items


def read_guide(html):
    # The guide ships a plain HTML copy of its tables in a noscript block.
    start = re.search(r'<h2\b[^>]*>Biomes and Biome Items in WoW: Forever</h2>', html)
    finish = re.search(r'<h2\b[^>]*>Zone-Specific Items in WoW: Forever</h2>', html)
    end = html.find("</table>", finish.end()) if finish else -1
    if not start or not finish or end < 0 or start.start() >= finish.start():
        raise ValueError("Wowhead's guide headings or tables were missing")
    parser = GuideTables()
    parser.feed(html[start.start():end + len("</table>")])
    biomes = {}
    areas = defaultdict(set)
    sets = {}
    for heading, tables in parser.tables.items():
        if heading.endswith(" Biome" + SECTION_SUFFIX):
            biome = heading.removesuffix(" Biome" + SECTION_SUFFIX)
            biomes[biome] = items_from(tables[0], "Effect in This Biome")
            for table in tables[1:]:
                for row in table[1:]:
                    for cell, _ in row:
                        for name in cell.splitlines():
                            if name.strip() not in ("", "-", "–", "—"):
                                areas[area_name(name)].add(biome)
        elif heading == "Biome Set Bonuses" + SECTION_SUFFIX:
            for row in tables[0][1:]:
                name, biomes_text, *_ = (cell[0] for cell in row)
                sets[name] = biomes_text

    if missing := EXPECTED_BIOMES - biomes.keys():
        raise ValueError(f"Missing biome sections: {', '.join(sorted(missing))}")
    if sum(map(len, biomes.values())) < 20 or len(areas) < 50:
        raise ValueError("Wowhead returned too little data for a reliable comparison")
    zone_items = items_from(parser.tables["Zone-Specific Items" + SECTION_SUFFIX][0], "Works In")
    return biomes, areas, sets, zone_items


def quote(text):
    # Write literal UTF-8 and strip inline WoW format escapes from third-party strings.
    return json.dumps(" ".join(text.split()).replace("|", "||"), ensure_ascii=False)


def sequence(values):
    return "{ " + ", ".join(map(quote, values)) + " }"


def render_item(item_id, item, known_required_levels, area_names=None):
    required_level = item.required_level or known_required_levels.get(item_id)
    fields = [str(item_id), quote(item.name), str(required_level or "nil")]
    if area_names is not None:
        fields.append(sequence(area_names))
    if item.item_level is not None:
        fields.append(f"itemLevel = {item.item_level}")
    if item.required_class:
        fields.append(f"requiredClass = {quote(item.required_class)}")
    return "{ " + ", ".join(fields) + " },"


def render_catalog(html):
    biomes, areas, sets, zone_items = read_guide(html)
    known_required_levels = {
        item_id: item.required_level
        for table in (*biomes.values(), zone_items)
        for item_id, item in table.items()
        if item.required_level is not None
    }
    lines = [
        "-- Generated by .github/biomebis/check_wowhead.py",
        f"-- {URL}",
        "local _, addon = ...",
        "",
        "addon.biomes = {",
    ]
    for biome, items in biomes.items():
        lines.append(f"    {{ name = {quote(biome)}, items = {{")
        for item_id, item in sorted(items.items(), key=lambda pair: (pair[1].name, pair[1].required_level or 0, pair[0])):
            lines.append(f"        {render_item(item_id, item, known_required_levels)}")
        lines.append("    } },")
    lines.extend(("}", "", "addon.areas = {"))
    for name, tags in sorted(areas.items()):
        lines.append(f"    [{quote(name)}] = {sequence(b for b in biomes if b in tags)},")
    lines.extend(("}", "", "addon.biomeSets = {"))
    for name, tags in sorted(sets.items()):
        lines.append(f"    [{quote(name)}] = {quote(tags)},")
    lines.extend(("}", "", "addon.zoneItems = {"))
    for item_id, item in sorted(zone_items.items(), key=lambda pair: pair[1].name):
        names = [area_name(zone) for zone in item.condition.split(",") if zone.strip()]
        lines.append(f"    {render_item(item_id, item, known_required_levels, names)}")
    lines.append("}")
    return "\n".join(lines) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--html", type=Path, help="Use a saved Wowhead response")
    parser.add_argument("--candidate", type=Path, help="Save an updated Lua candidate when the data differs")
    args = parser.parse_args()
    try:
        if args.html:
            html = args.html.read_text(encoding="utf-8")
        else:
            with urlopen(Request(URL, headers={"User-Agent": "BiomeBiS/0.1 (Forever catalog check)"}), timeout=30) as response:
                html = response.read(5_000_000).decode("utf-8")
        catalog = render_catalog(html)
        current = CATALOG.read_text(encoding="utf-8") if CATALOG.exists() else ""
    except (OSError, ValueError, KeyError, IndexError) as exc:
        report(f"Wowhead catalog check unavailable. {exc}")
        return 1

    if catalog == current:
        report("Wowhead's guide matches the committed biome catalog.")
        return 0
    if args.candidate:
        args.candidate.parent.mkdir(parents=True, exist_ok=True)
        args.candidate.write_text(catalog, encoding="utf-8", newline="\n")
    changes = list(difflib.unified_diff(current.splitlines(), catalog.splitlines(), n=0, lineterm=""))
    shown = changes[:200]
    report("Wowhead's biome catalog changed. Review the additions and removals before updating the addon.",
           shown + (["Further changes appear in the candidate artifact."] if len(shown) < len(changes) else []))
    return 0


def report(message, changes=()):
    print(message)
    for line in changes:
        print(f"  {line}")
    if summary := os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(summary, "a", encoding="utf-8") as stream:
            stream.write(f"## Biome BiS catalog\n\n{message}\n")
            if changes:
                stream.write("\n" + "\n".join(f"    {line}" for line in changes) + "\n")


if __name__ == "__main__":
    raise SystemExit(main())
