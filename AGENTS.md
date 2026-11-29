# Agent guide

This repository is a single Claude Code skill: `1c-dev`, at
`.claude/skills/1c-dev/`.

- Start from `.claude/skills/1c-dev/SKILL.md`. It sets the working method and
  points to the references and scripts.
- `references/pitfalls.md` applies to every answer; `references/bsl-language.md`
  is the syntax reference.
- The `scripts/` are static checkers you run on generated code (BSL Language
  Server wrapper, query-text checker, extension-dump checker, schema reader).
  They need Python 3; `bslcheck.py` needs the BSL Language Server on PATH.

---
*1c-dev (lite) · © 2026 AliyuYahaya · github.com/AliyuYahaya/1c-dev-lite*
