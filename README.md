# 1c-dev (lite)

A general-purpose [Claude Code](https://docs.claude.com/en/docs/claude-code) **skill** for building, changing,
explaining and reviewing **1C:Enterprise 8.3** applications — BSL (English or Russian syntax), managed forms,
catalogs, documents, posting, registers, query language, DCS reports, print forms, roles, configuration extensions
and HTTP services, including agent-driven builds from the command line via XML dumps.

## What's inside

```
.claude/skills/1c-dev/
├── SKILL.md                     # the working method: how to write, build, teach and review 1C code
├── references/
│   ├── bsl-language.md          # BSL syntax, EN/RU keyword table, collections, events, debugging
│   └── pitfalls.md              # general platform traps to check every answer against
└── scripts/
    ├── bslcheck.py              # run the BSL Language Server (static check) over .bsl files
    ├── querycheck.py            # catch query-text bugs the compiler never sees (fields, aliases, globals)
    ├── extcheck.py              # validate an extension XML dump before /LoadConfigFromFiles
    ├── configschema.py          # read a text schema dump (show / find / summary)
    ├── 1c-pipeline.sh / .ps1    # command-line build/check helpers
    └── examples/querycheck-bad.bsl
```

## Install

Drop the skill into a project or your user config so Claude Code discovers it:

```bash
# per-project
git clone https://github.com/AliyuYahaya/1c-dev-lite
cp -r 1c-dev-lite/.claude/skills/1c-dev <your-project>/.claude/skills/

# or user-wide
cp -r 1c-dev-lite/.claude/skills/1c-dev ~/.claude/skills/
```

The skill triggers when you ask for 1C code or design, say "1C" / "1С" / "BSL" / "Designer", mention
`.cfe` / `.epf` / `.erf` / `.dt`, or paste a 1C task brief.

## Checker scripts

Python 3. `bslcheck.py` also needs the [BSL Language Server](https://github.com/1c-syntax/bsl-language-server) on
your `PATH`. Set `V8STD_DATA_DIR` to a folder of standard files to have `bslcheck.py` name the development standard
each finding breaks. The 1C development standards are published publicly at
[v8std.ru](https://v8std.ru/) and (in English) on kb.1ci.com.

## License

MIT — see [LICENSE](LICENSE).

---
*1c-dev (lite) · © 2026 AliyuYahaya · github.com/AliyuYahaya/1c-dev-lite*
