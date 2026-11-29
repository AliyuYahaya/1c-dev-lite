#!/usr/bin/env python3
# 1c-dev (lite) · © 2026 AliyuYahaya · github.com/AliyuYahaya/1c-dev-lite
"""Look up real metadata in a configuration schema dump (CATALOG/DOCUMENT/REGISTER text format).

  python3 configschema.py summary                 # counts per kind
  python3 configschema.py show Companies          # one object: attributes, tabular sections, fields
  python3 configschema.py find Department         # every object/attribute/field whose name contains the text
  python3 configschema.py list documents          # names of all catalogs | documents | registers

The dump is $ONEC_SCHEMA, else the first *.txt in a config/ folder in the current dir or an ancestor.
It lists names only (no types): say so when you rely on it, and ask for types when they matter.
"""
from __future__ import annotations

import os
import re
import sys
from pathlib import Path

KINDS = {"CATALOG": "Catalog", "DOCUMENT": "Document", "REGISTER": "AccumulationRegister",
         "ENUM": "Enum", "INFORMATION REGISTER": "InformationRegister"}
LINE = re.compile(r"^(\s*)([A-Z][A-Z ]+?):\s*(.+?)\s*$")


def find_dump() -> Path:
    env = os.environ.get("ONEC_SCHEMA")
    if env:
        return Path(env).expanduser()
    for p in [Path.cwd(), *Path.cwd().parents]:
        hits = sorted((p / "config").glob("*.txt")) if (p / "config").is_dir() else []
        if hits:
            return hits[0]
    sys.exit("No schema dump: put it in ./config/<name>.txt or set ONEC_SCHEMA")


def parse(path: Path) -> list[dict]:
    objs, cur, ts = [], None, None
    for raw in path.read_text(encoding="utf-8").splitlines():
        m = LINE.match(raw)
        if not m:
            continue
        indent, tag, name = len(m.group(1)), m.group(2), m.group(3)
        if indent == 0 and tag in KINDS:
            cur = {"kind": KINDS[tag], "name": name, "attributes": [], "dimensions": [], "resources": [],
                   "tabular": {}, "values": []}
            objs.append(cur)
            ts = None
        elif cur is None:
            continue
        elif tag == "TABULAR SECTION":
            ts = name
            cur["tabular"][ts] = []
        elif tag == "FIELD" and ts:
            cur["tabular"][ts].append(name)
        elif tag == "ATTRIBUTE":
            cur["attributes"].append(name)
        elif tag == "DIMENSION":
            cur["dimensions"].append(name)
        elif tag == "RESOURCE":
            cur["resources"].append(name)
        elif tag == "VALUE":
            cur["values"].append(name)
    return objs


def show(o: dict) -> None:
    print(f"{o['kind']}.{o['name']}")
    for key in ("dimensions", "resources", "attributes", "values"):
        if o[key]:
            print(f"  {key}: " + ", ".join(o[key]))
    for ts, fields in o["tabular"].items():
        print(f"  tabular section {ts}: " + ", ".join(fields))


def main() -> None:
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    cmd, arg = sys.argv[1], " ".join(sys.argv[2:])
    path = find_dump()
    objs = parse(path)
    if cmd == "summary":
        print(f"{path}")
        for k in sorted({o['kind'] for o in objs}):
            print(f"  {k}: {sum(o['kind'] == k for o in objs)}")
    elif cmd == "show":
        hits = [o for o in objs if o["name"].lower() == arg.lower()] or \
               [o for o in objs if arg.lower() in o["name"].lower()]
        if not hits:
            kinds = ", ".join(sorted({o["kind"] for o in objs}))
            sys.exit(f"'{arg}' is not in {path.name}. This dump only covers: {kinds}. If the object is of "
                     "another kind, it may still exist: ask the user. If it is of a covered kind, do not assume "
                     "it exists; ask or propose creating it.")
        for o in hits[:5]:
            show(o)
    elif cmd == "find":
        a = arg.lower()
        for o in objs:
            full = f"{o['kind']}.{o['name']}"
            if a in o["name"].lower():
                print(full)
            for key in ("attributes", "dimensions", "resources"):
                for n in o[key]:
                    if a in n.lower():
                        print(f"{full}  {key[:-1]}: {n}")
            for ts, fields in o["tabular"].items():
                for n in fields:
                    if a in n.lower() or a in ts.lower():
                        print(f"{full}.{ts}  field: {n}")
    elif cmd == "list":
        want = {"catalogs": "Catalog", "documents": "Document", "registers": "AccumulationRegister",
                "enums": "Enum"}.get(arg.lower())
        print("\n".join(o["name"] for o in objs if not want or o["kind"] == want))
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
