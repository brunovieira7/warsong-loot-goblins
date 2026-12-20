"""Build the release zip that WowUp installs from GitHub.

    python tools/package.py [--tag v0.4.1] [--out dist]

Writes <out>/WarsongLootGoblins-<version>-forever.zip (one top-level WarsongLootGoblins/ folder, as WowUp and a manual
unzip into Interface\\AddOns expect) and <out>/release.json (BigWigs packager format: WowUp reads its "forever" flavor).
Fails if the .toc "## Version", W.VERSION in Core.lua and the tag (when given) disagree.
"""
import argparse
import json
import re
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ADDON = "WarsongLootGoblins"
SRC = ROOT / "src" / ADDON
SKIP = re.compile(r"(\.bak|~$|\.orig$|^\.)", re.I)  # editor/backup leftovers never ship


def toc_field(toc_text, field):
    m = re.search(r"^## %s:\s*(.+?)\s*$" % re.escape(field), toc_text, re.M)
    return m and m.group(1)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--tag", help="git tag being released, e.g. v0.4.1")
    ap.add_argument("--out", default=str(ROOT / "dist"))
    args = ap.parse_args()

    toc_text = (SRC / (ADDON + ".toc")).read_text(encoding="utf-8")
    toc_version = toc_field(toc_text, "Version")
    m = re.search(r'^W\.VERSION\s*=\s*"([^"]+)"', (SRC / "Core.lua").read_text(encoding="utf-8"), re.M)
    core_version = m and m.group(1)
    errors = []
    if toc_version != core_version:
        errors.append("toc ## Version is %s but Core.lua W.VERSION is %s" % (toc_version, core_version))
    if args.tag and args.tag.lstrip("vV") != toc_version:
        errors.append("tag %s does not match version %s" % (args.tag, toc_version))
    interfaces = [int(x) for x in re.findall(r"\d+", toc_field(toc_text, "Interface") or "")]
    forever = [i for i in interfaces if 16000 <= i < 17000]
    if not forever:
        errors.append("## Interface has no Forever (16xxx) number")
    if errors:
        sys.exit("package.py: " + "; ".join(errors))

    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    zip_name = "%s-%s-forever.zip" % (ADDON, toc_version)
    files = sorted(p for p in SRC.rglob("*") if p.is_file() and not SKIP.search(p.name))
    with zipfile.ZipFile(out / zip_name, "w", zipfile.ZIP_DEFLATED) as z:
        for p in files:
            z.write(p, "%s/%s" % (ADDON, p.relative_to(SRC).as_posix()))

    release = {"releases": [{
        "name": ADDON,
        "version": toc_version,
        "filename": zip_name,
        "nolib": False,
        "metadata": [{"flavor": "forever", "interface": max(forever)}],
    }]}
    (out / "release.json").write_text(json.dumps(release), encoding="utf-8")
    print("%s: %d files, version %s, interface %d" % (out / zip_name, len(files), toc_version, max(forever)))


if __name__ == "__main__":
    main()
