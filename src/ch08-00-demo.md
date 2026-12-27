# Chapter 8: Demo

<!-- DOC_STATUS_START -->
**Chapter Status**: ✅ Works in a build with the `demo` feature

| Status | Count | Examples |
|--------|-------|----------|
| ✅ Working | 4 | `pmat demo --cli`, the web page, `--format json`, the refusal of the default build |
| ⚠️ Not Implemented | 0 | — |
| ❌ Broken | 0 | — |
| 📋 Planned | 0 | — |

*Last updated: 2026-12-27*
*PMAT version: pmat 3.76.0*
<!-- DOC_STATUS_END -->

`pmat demo` shows the measurements of a project, as a web page or as a printed
report. It runs six checks through the same functions as the MCP tools. Each one
comes with its time and with the command that tells you more.

**Before 3.76.0 the demo showed made-up numbers**, such as 25 files and a test
coverage of 0.85 for every project
([#2795](https://github.com/paiml/paiml-mcp-agent-toolkit/issues/2795)). Do not
trust a page from an older version.

## Install it

`cargo install pmat` gives you a build without the demo:

```bash
pmat demo -p . --cli
```

```
Error: Demo feature not enabled. Build with --features demo
```

The exit code is 1. This build has it:

```bash
cargo install pmat --features demo
```

## Print the report

```bash
pmat demo -p . --cli
```

For a project with one file:

```
pmat 3.76.0 on /tmp/small

Technical debt grade (32 ms)
  Files: 1
  Score: 90.9
  Grade: A
  More: pmat tdg

Complexity (21 ms)
  Files: 1
  Files that could not be read: 0
  Function | File | Cyclomatic | Cognitive
  a | /tmp/small/src/lib.rs | 2 | 1
  unused | /tmp/small/src/lib.rs | 1 | 0
  More: pmat analyze complexity

Comments that admit debt (21 ms)
  Files: 1
  Comments: 1
  More: pmat analyze satd

Dead code (18 ms)
  Files: 1
  Unused items: 1
  More: pmat analyze dead-code

Dependency graph (20 ms)
  Nodes: 3
  Edges: 0
  More: pmat analyze dag

Changes (3 ms)
  Commits in 30 days: 1
  Changed files: 2
  File | Commits | Authors
  Cargo.toml | 1 | 1
  src/lib.rs | 1 | 1
  More: pmat analyze churn
```

A check that fails does not disappear. The report names it, with the reason.
In a folder without git, for example, that is the check of the changes.

## Get it as JSON

```bash
pmat demo -p . --cli --format json
```

`checks` is a list. Each entry has a `title`, the `command`, `duration_ms` and
either the `result` of the MCP tool or an `error`. `--format yaml` has the same
structure.

## Open the web page

```bash
pmat demo -p . --port 3000 --no-browser
```

The page is at `http://127.0.0.1:3000/`, the same data as JSON at
`/report.json`. Without `--port`, it takes a free port and prints the address.
Without `--no-browser`, it opens the page.

## Options

| Option | Meaning |
|------|---------|
| `-p, --path <PATH>` | The project. Default: the current folder. The path always needs `-p` |
| `--repo <REPO>` | A GitHub address, a local path or `gh:owner/repo` |
| `--url <URL>` | The address of a repository to clone |
| `--cli` | Print the report instead of showing the page |
| `-f, --format <FORMAT>` | The format of the printed report, `table` by default |
| `--port <PORT>` | The port of the page |
| `--no-browser` | Do not open a browser |

3.76.0 removed the options that did nothing: `--protocol`, `--show-api`,
`--target-nodes`, `--centrality-threshold`, `--merge-threshold`,
`--skip-vendor`, `--no-skip-vendor`, `--max-line-length` and `--debug-output`.

## Without the demo

| Part of the demo | Command in every build |
|--------------|-------------|
| Technical debt grade | `pmat tdg .` |
| Complexity, debt in comments, dead code, graph, changes | `pmat analyze complexity`, `satd`, `dead-code`, `dag`, `churn` — [Chapter 5](ch05-00-analyze-suite.md) |
| One report about everything | `pmat report -p . --md` — [Chapter 9](ch09-00-report.md) |
| The MCP tools | `pmat --mode mcp` — [Chapter 3.4](ch03-04-mcp-transports.md) |
