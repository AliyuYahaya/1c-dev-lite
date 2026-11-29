#!/usr/bin/env python3
# 1c-dev (lite) · © 2026 AliyuYahaya · github.com/AliyuYahaya/1c-dev-lite
"""Static check of 1C (BSL) code with BSL Language Server.

  python3 bslcheck.py Module.bsl other_dir/          # check .bsl files / folders
  python3 bslcheck.py response.md                    # check every ```bsl block in a Markdown answer
  python3 bslcheck.py response.md --all              # include Information-level notes

Prints errors and warnings per file/block with line numbers; exit code 1 if any Error was found.
Needs BSL LS: $BSL_LS_JAR or tools/bsl-ls/*-exec.jar (with Java 17+), else the launcher the 1C-standards MCP
installer downloads (~/.local/share/v8std-mcp or %LOCALAPPDATA%\v8std-mcp; Java bundled).
If standards data is found ($V8STD_DATA_DIR, a standards/ folder or "Стандарты разработки 1С MCP/data" in this or a
parent folder), each finding is followed by
the 1C development standard(s) it breaks, with a v8std.ru link.
Limits: no 1C platform here, so platform-context checks (unknown global methods, wrong types) are limited; it does
not prove the code compiles in Designer (F7) or behaves correctly. It catches parse errors, missing EndIf/EndDo/Return,
unused variables, common anti-patterns and style issues.
"""
from __future__ import annotations

import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
CONFIG = {"language": "en", "diagnostics": {"parameters": {
    "LineLength": {"maxLineLength": 120},
    # English-only configurations: NStr("en = '...'") is complete; don't demand Russian.
    "MultilingualStringHasAllDeclaredLanguages": {"declaredLanguages": "en"},
    "MultilingualStringUsingWithTemplate": {"declaredLanguages": "en"},
    # doc-comment rules are style noise for answers and exercises
    "MissingParameterDescription": False,
    "MissingReturnedValueDescription": False,
}}}
FENCE = re.compile(r"^```bsl[^\n]*\n(.*?)^```", re.S | re.M)
SEVERITY_ORDER = {"Error": 0, "Warning": 1, "Information": 2, "Hint": 3}


STD_FOLDER = "Стандарты разработки 1С MCP"


def _search_roots() -> list[Path]:
    return [Path.cwd(), *Path.cwd().parents, *HERE.parents]


def bsl_command() -> list[str]:
    """Command prefix that runs BSL LS: the jar via Java, or the MCP-installed launcher."""
    env = os.environ.get("BSL_LS_JAR")
    if env and Path(env).is_file():
        return ["java", "-jar", env]
    for p in _search_roots():
        hits = sorted((p / "tools" / "bsl-ls").glob("*-exec.jar")) if (p / "tools" / "bsl-ls").is_dir() else []
        if hits:
            return ["java", "-jar", str(hits[-1])]
    if sys.platform == "win32":
        tools = Path(os.environ.get("LOCALAPPDATA", Path.home() / "AppData" / "Local")) / "v8std-mcp"
        name = "bsl-language-server.exe"
    else:
        tools = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local" / "share") / "v8std-mcp"
        name = "bsl-language-server"
    tools = Path(os.environ.get("V8STD_TOOLS_DIR") or tools) / "bsl-language-server"
    current = tools / "current.txt"
    if current.exists():
        for exe in sorted((tools / current.read_text().strip()).rglob(name)):
            if exe.is_file() and "runtime" not in exe.parts:
                return [str(exe)]
    sys.exit("BSL Language Server not found: set BSL_LS_JAR, put the jar in tools/bsl-ls/, "
             "or install the 1C-standards MCP (it downloads BSL LS).")


def load_standards() -> tuple[dict[str, list[int]], dict[int, str]]:
    """Diagnostic code -> standard numbers, and standard number -> title, from the standards MCP data."""
    dirs = [Path(os.environ["V8STD_DATA_DIR"])] if os.environ.get("V8STD_DATA_DIR") else []
    dirs += [d for p in _search_roots()
             for d in (p / "mcp" / "v8std-mcp" / "data", p / "standards", p / STD_FOLDER / "data")]
    for d in dirs:
        diag, cat = d / "bsl_diagnostics.json", d / "catalog.json"
        if diag.is_file():
            codes = {k: v.get("standards", []) for k, v in
                     json.loads(diag.read_text(encoding="utf-8")).get("diagnostics", {}).items()}
            titles = {}
            if cat.is_file():
                titles = {s["id"]: s["title"] for s in json.loads(cat.read_text(encoding="utf-8")).get("standards", [])}
            return codes, titles
    return {}, {}


def collect(paths: list[str], src: Path) -> dict[str, str]:
    """Copy inputs into src/; return {copied file name: human label}."""
    labels = {}
    n = 0
    for raw in paths:
        p = Path(raw)
        files = sorted(p.rglob("*.bsl")) if p.is_dir() else [p]
        for f in files:
            if f.suffix.lower() == ".md":
                text = f.read_text(encoding="utf-8")
                for i, m in enumerate(FENCE.finditer(text), 1):
                    n += 1
                    line = text[: m.start()].count("\n") + 2  # first code line in the .md
                    name = f"block{n:03d}.bsl"
                    (src / name).write_text(m.group(1), encoding="utf-8")
                    labels[name] = f"{f.name} block {i} (starts at line {line})"
            elif f.suffix.lower() == ".bsl" and f.is_file():
                n += 1
                name = f"file{n:03d}_{f.name}"
                (src / name).write_text(f.read_text(encoding="utf-8-sig"), encoding="utf-8")
                labels[name] = str(f)
    return labels


def main() -> None:
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    show_all = "--all" in sys.argv
    if not args:
        sys.exit(__doc__)
    command = bsl_command()
    with tempfile.TemporaryDirectory() as tmp:
        tmp = Path(tmp)
        src, out = tmp / "src", tmp / "out"
        src.mkdir()
        out.mkdir()
        labels = collect(args, src)
        if not labels:
            sys.exit("No .bsl files or ```bsl blocks found.")
        cfg = tmp / "bsl-ls.json"
        cfg.write_text(json.dumps(CONFIG), encoding="utf-8")
        cmd = [*command, "analyze", "-q", "-c", str(cfg), "--srcDir", str(src),
               "--outputDir", str(out), "--reporter", "json"]
        proc = subprocess.run(cmd, capture_output=True, text=True)
        report = out / "bsl-json.json"
        if not report.exists():
            sys.exit("Analyzer failed:\n" + proc.stdout[-2000:] + proc.stderr[-2000:])
        data = json.loads(report.read_text(encoding="utf-8"))

    std_codes, std_titles = load_standards()
    broken: set[int] = set()
    errors = 0
    for info in sorted(data.get("fileinfos", []), key=lambda x: x["path"]):
        name = Path(info["path"]).name
        diags = [d for d in info.get("diagnostics", []) if show_all or d["severity"] in ("Error", "Warning")]
        diags.sort(key=lambda d: (SEVERITY_ORDER.get(d["severity"], 9), d["range"]["start"]["line"]))
        errors += sum(d["severity"] == "Error" for d in diags)
        status = "OK" if not diags else f"{len(diags)} issue(s)"
        print(f"== {labels.get(name, name)}: {status}")
        for d in diags:
            print(f"   line {d['range']['start']['line'] + 1}: [{d['severity']}] {d['code']}: {d['message']}")
            for n in std_codes.get(d["code"], []):
                broken.add(n)
                print(f"      → std #{n} «{std_titles.get(n, '?')}»")
    print(f"\n{len(labels)} file(s)/block(s) checked, {errors} error(s).")
    if broken:
        print("Standards broken (full text: get_standard, data/standards/<n>.md or https://v8std.ru/std/<n>/):")
        for n in sorted(broken):
            print(f"  #{n} «{std_titles.get(n, '?')}» https://v8std.ru/std/{n}/")
    elif not std_codes:
        print("(standard numbers unavailable: standards folder not found)")
    sys.exit(1 if errors else 0)


if __name__ == "__main__":
    main()
