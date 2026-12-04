"""Report the latest US WoW Forever build against the addon's build reference."""

import argparse
import csv
import json
import os
from pathlib import Path
import re
from urllib.request import urlopen


VERSION_URL = "https://us.version.battle.net/v2/products/wowf/versions"
ROOT = Path(__file__).resolve().parents[2]


def read_build(text, region):
    table = csv.reader(text.splitlines(), delimiter="|")
    columns = [cell.split("!", 1)[0] for cell in next(table, [])]
    required = {"Region", "BuildId", "VersionsName"}
    if len(columns) != len(set(columns)) or not required.issubset(columns):
        raise ValueError("Unexpected Blizzard version table")
    rows = [dict(zip(columns, row)) for row in table if len(row) == len(columns)]
    region_rows = [row for row in rows if row["Region"] == region]
    if len(region_rows) != 1:
        raise ValueError(f"Expected one Blizzard version row for {region}")
    row = region_rows[0]
    version = re.fullmatch(r"(1\.\d{1,2}\.\d{1,2})\.([1-9]\d{0,9})", row["VersionsName"])
    if not version or row["BuildId"] != version[2]:
        raise ValueError("Blizzard build number and version name disagree")
    return version[1], int(version[2])


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--versions", type=Path, help="Read a saved Blizzard version table")
    args = cli.parse_args()
    reference = json.loads((ROOT / ".github/wow-version.json").read_text(encoding="utf-8"))
    toc = (ROOT / "BiomeBiS/BiomeBiS.toc").read_text(encoding="utf-8")
    if not re.search(rf'^## Interface: {reference["interface"]}$', toc, re.MULTILINE):
        raise ValueError("Biome BiS TOC and build reference disagree")
    if args.versions:
        body = args.versions.read_text(encoding="utf-8")
    else:
        with urlopen(VERSION_URL, timeout=25) as response:
            body = response.read(65_536).decode("utf-8")
    patch, build = read_build(body, reference["region"])
    if build < reference["build"] or (build == reference["build"] and patch != reference["patch"]):
        raise ValueError("Blizzard returned a build older than or inconsistent with the reference")
    report = f"Live WoW Forever {patch}, build {build}. Biome BiS reference build {reference['build']}."
    if patch != reference["patch"]:
        report += " Verify the addon's Interface number for the new game patch."
    elif build > reference["build"]:
        report += " A newer build is available for the same game patch."
    print(report)
    if summary := os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(summary, "a", encoding="utf-8") as stream:
            stream.write(f"## WoW Forever build\n\n{report}\n")


if __name__ == "__main__":
    main()
