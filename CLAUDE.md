# CLAUDE.md — nvim-config

@AGENTS.md

規則の芯は上の [AGENTS.md](AGENTS.md)。ここには Claude Code だけのことを置く。

- 役割は `.claude/agents/maker.md` / `checker.md`、横断監査は `.claude/workflows/audit.js`。通常の起動が自動で Maker / Checker になるわけではない。
- 役割ガードと Stop hook は誤操作と忘れを防ぐ補助で、権限の境界ではない。迂回しない。
- green を確認した内容と違う作業木を残して終えようとすると、Stop hook が同じ内容については一度だけ検証を促す。

@docs/tasks.md
