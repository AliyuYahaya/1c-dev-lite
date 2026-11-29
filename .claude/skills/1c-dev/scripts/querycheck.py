#!/usr/bin/env python3
# 1c-dev (lite) · © 2026 AliyuYahaya · github.com/AliyuYahaya/1c-dev-lite
"""Checks BSL LS and Designer do not make: query text inside BSL strings, and run-time-only traps.

  python3 querycheck.py Module.bsl [more.bsl|dir] [--dump <DumpConfigToFiles folder>]

Without --dump: PRESENTATION aliases in ORDER BY / GROUP BY, table aliases that equal a column alias,
SetPrivilegedMode(False/<var>) in a method that never set it.
With --dump (an XML dump of the configuration): also `.Ref.Description` / `.Code` on catalogs that have no
Description or Code, and local variables named like a common module (`Users = ...`).
Prints findings with file:line; exit code 1 if any were found. Heuristic: read each finding, don't trust blindly.
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

ALIAS = re.compile(r"\bAS\s+(\w+)\b", re.I)
PRES_ALIAS = re.compile(r"PRESENTATION\s*\([^()]*\)\s*(?:,\s*\"\"[^\"]*\"\"\s*\))?\s+AS\s+(\w+)", re.I)
TABLE_ALIAS = re.compile(r"(?:\bFROM|\bJOIN|^)\s*[\w.]+(?:\([^()]*\))?\s+AS\s+(\w+)", re.I | re.M)
GLOBALS = {"Catalogs", "Documents", "Metadata", "Constants", "Enums", "InformationRegisters",
           "AccumulationRegisters", "AccountingRegisters", "Reports", "DataProcessors", "SessionParameters",
           "ExchangePlans", "ChartsOfAccounts", "BusinessProcesses", "Tasks", "ChartsOfCharacteristicTypes"}


def queries(lines: list[str]):
    """Yield (start line, text) for each query string: runs of lines whose content starts with |."""
    start, buf = None, []
    for i, line in enumerate(lines, 1):
        s = line.strip()
        if s.startswith("|") or (start is None and re.search(r'"\s*(SELECT|ВЫБРАТЬ)\b', s, re.I)):
            if start is None:
                start = i
            buf.append((i, s.lstrip("|").split("//")[0] if s.startswith("|") else s[s.index('"') + 1:]))
        elif start is not None:
            yield start, buf
            start, buf = None, []
    if start is not None:
        yield start, buf


def batches(buf):
    """Split a query string into batch statements on ';' lines."""
    part = []
    for item in buf:
        if item[1].strip().startswith(";"):
            yield part
            part = []
        else:
            part.append(item)
    yield part


def check_query(stmt, report, earlier_columns=frozenset(), sections=None):
    text = "\n".join(t for _, t in stmt)
    pres = {m.group(1).lower() for m in PRES_ALIAS.finditer(text)}
    # Section-aware: aliases in a SELECT list are columns, aliases in a FROM/JOIN part are tables.
    tables, columns, section = set(), set(), None
    for _, t in stmt:
        up = t.strip().upper()
        if re.match(r"^(SELECT|ВЫБРАТЬ)\b", up) or re.search(r"\(\s*SELECT\b", up):
            section = "select"
        elif re.match(r"^(FROM|ИЗ)\b", up):
            section = "from"
        elif re.match(r"^(WHERE|GROUP BY|ORDER BY|HAVING|INDEX BY|UNION|INTO|ГДЕ|СГРУППИРОВАТЬ|УПОРЯДОЧИТЬ)\b", up):
            section = None
        for m in ALIAS.finditer(t):
            if section == "select":
                columns.add(m.group(1).lower())
            elif section == "from":
                tables.add(m.group(1).lower())
        if section == "select" and re.match(r"^\)?\s*AS\s+\w+", t.strip(), re.I):
            tables.update(m.group(1).lower() for m in ALIAS.finditer(t))
    clause = None
    for line, t in stmt:
        s = t.strip().rstrip('",;)').strip()
        up = s.upper()
        if up in ("ORDER BY", "GROUP BY", "УПОРЯДОЧИТЬ ПО", "СГРУППИРОВАТЬ ПО"):
            clause = up
            continue
        if clause:
            if re.match(r"^(FROM|WHERE|HAVING|INTO|UNION|SELECT|TOTALS|INDEX)\b", up) or not s:
                clause = None
            else:
                name = re.sub(r"\s+(DESC|ASC)$", "", s.rstrip(",").strip(), flags=re.I)
                if name.lower() in pres:
                    report(line, f"{clause} by PRESENTATION alias '{name}': order/group by the reference instead (pitfall 22e)")
                if "PRESENTATION(" in up:
                    report(line, f"PRESENTATION() in {clause} is not allowed (pitfall 22e)")
    for clash in sorted(tables & set(earlier_columns)):
        report(stmt[0][0], f"table alias '{clash}' is also a column of a temp table in this query: 'Ambiguous field' (pitfall 22f)")
    if sections:
        for obj in re.findall(r"\b(?:Document|Catalog)\.(\w+)\s+AS\b", text):
            for clash in sorted(tables & sections.get(obj, set())):
                report(stmt[0][0], f"table alias '{clash}' is also a tabular section of {obj}: 'Ambiguous field' (pitfall 22f)")
    return columns


def no_description(dump: Path):
    """Catalogs without Description / Code, attribute name -> catalog types, object -> tabular section names."""
    nodesc, nocode, refs, sections = set(), set(), {}, {}
    for f in (dump / "Catalogs").glob("*.xml"):
        t = f.read_text(encoding="utf-8-sig", errors="ignore")
        if re.search(r"<DescriptionLength>0</DescriptionLength>", t):
            nodesc.add(f.stem)
        if re.search(r"<CodeLength>0</CodeLength>", t):
            nocode.add(f.stem)
    for f in dump.glob("*/*.xml"):
        t = f.read_text(encoding="utf-8-sig", errors="ignore")
        for m in re.finditer(r"<(?:Attribute|Dimension|Resource)\b.*?<Name>(\w+)</Name>(.*?)</(?:Attribute|Dimension|Resource)>",
                             t, re.S):
            types = set(re.findall(r"cfg:CatalogRef\.(\w+)", m.group(2)[:3000]))
            if types:
                refs.setdefault(m.group(1), set()).update(types)
        if f.parent.name in ("Documents", "Catalogs"):
            sections[f.stem] = {n.lower() for n in re.findall(r"<TabularSection\b.*?<Name>(\w+)</Name>", t, re.S)}
    return nodesc, nocode, refs, sections


def check_file(path: Path, dump_info, modules: set[str], out: list[str]):
    lines = path.read_text(encoding="utf-8-sig", errors="ignore").splitlines()

    def report(line, msg):
        out.append(f"{path}:{line}: {msg}")

    for _, buf in queries(lines):
        seen: set[str] = set()
        for stmt in batches(buf):
            if stmt:
                seen |= check_query(stmt, report, frozenset(seen), dump_info[3] if dump_info else None)
        if dump_info:
            nodesc, nocode, refs, _ = dump_info
            for line, t in buf:
                for attr, field in re.findall(r"\.(\w+)\.(Description|Code)\b", t):
                    types = refs.get(attr)
                    lacking = nodesc if field == "Description" else nocode
                    if types and types <= lacking:
                        report(line, f"'{attr}.{field}': catalog {', '.join(sorted(types))} has no {field} (pitfall 22d)")

    method, sets = None, False
    for i, line in enumerate(lines, 1):
        s = line.strip()
        if re.match(r"^(Procedure|Function|Процедура|Функция)\s", s, re.I):
            method, sets = s.split("(")[0], False
        elif re.match(r"^(EndProcedure|EndFunction|КонецПроцедуры|КонецФункции)", s, re.I):
            method = None
        if re.search(r"SetPrivilegedMode\s*\(\s*True\s*\)", s, re.I):
            sets = True
        elif method and not sets and re.search(r"SetPrivilegedMode\s*\(\s*(?!True)\w+\s*\)", s, re.I):
            report(i, f"SetPrivilegedMode(...) in {method} which never set it: fails at run time (pitfall 38a)")
        m = re.match(r"^(\w+)\s*=(?!=)", s)
        if m and (m.group(1) in GLOBALS or m.group(1) in modules):
            report(i, f"variable '{m.group(1)}' is a global name (common module or manager): not writable (pitfall 12a)")


def main(argv: list[str]) -> int:
    dump = None
    if "--dump" in argv:
        k = argv.index("--dump")
        dump = Path(argv[k + 1])
        argv = argv[:k] + argv[k + 2:]
    files = [f for a in argv if not a.startswith("--")
             for f in (sorted(Path(a).rglob("*.bsl")) if Path(a).is_dir() else [Path(a)]) if f.suffix == ".bsl"]
    if not files:
        print(__doc__)
        return 2
    dump_info = no_description(dump) if dump else None
    modules = {f.stem for f in (dump / "CommonModules").glob("*.xml")} if dump else set()
    out: list[str] = []
    for f in files:
        check_file(f, dump_info, modules, out)
    print("\n".join(out) if out else f"querycheck: {len(files)} file(s), no findings")
    return 1 if out else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
