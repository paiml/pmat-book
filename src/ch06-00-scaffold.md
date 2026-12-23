# Chapter 6: The Scaffold Command - Project and Agent Generation

<!-- DOC_STATUS_START -->
**Chapter Status**: ✅ 100% Working (9/9 examples)

| Status | Count | Examples |
|--------|-------|----------|
| ✅ Working | 9 | Run with PMAT 3.75.1 |
| ⚠️ Not Implemented | 0 | See "What PMAT Refuses" |
| ❌ Broken | 0 | Known issues, needs fixing |
| 📋 Planned | 0 | Future roadmap features |

*Last updated: 2026-12-23*  
*PMAT version: pmat 3.75.1*  
*Test-Driven: `tests/ch06/test_scaffold.sh`*
<!-- DOC_STATUS_END -->

`pmat scaffold` writes the first files of a project, so that you don't start from an empty folder. It has four kinds of output:

| Command | What it creates |
|---|---|
| `pmat scaffold project` | A Makefile, a README and a `.gitignore` for a Rust, Deno or Python project |
| `pmat scaffold agent` | A Rust project for an agent, for example an MCP server |
| `pmat scaffold wasm` | A Rust library for WebAssembly |
| `pmat scaffold create-subagent` | A sub-agent definition for Claude Code |

> **Changed in 3.75.1.** Earlier versions of this chapter described templates, features, configuration files and an interactive mode that do not exist. The commands below were all run with 3.75.1.

## Project Files

```bash
pmat scaffold project rust \
    --templates makefile,readme,gitignore \
    -p project_name=my_tool \
    -p description="My tool"
```

```text
✅ Created: my_tool/README.md
✅ Created: my_tool/Makefile
✅ Created: my_tool/.gitignore

🚀 Project scaffolded successfully!
```

There are three templates, `makefile`, `readme` and `gitignore`, and three toolchains, `rust`, `deno` and `python-uv`. PMAT does not create `Cargo.toml` or source files; use `cargo new` for those.

The Makefile needs `project_name`, and the README needs `project_name` and `description`. When one is missing, PMAT names it and exits with 1 (up to 3.75.0 with 0):

```text
  - makefile: Parameter validation failed: project_name - required parameter(s) missing. Add:
  -p project_name=<value>  (The name of the Rust project)
```

## Agents

```bash
# The four templates
pmat scaffold list-templates
```

```text
  • calculator - Deterministic calculator agent with verified operations
  • hybrid - Hybrid agent with deterministic core and probabilistic wrapper
  • mcp-server - MCP tool server with async handlers and resource management
  • state-machine - State machine agent with transitions and invariants
```

### An MCP Server

```bash
pmat scaffold agent --name my_agent --template mcp-server
```

The name may contain letters, digits and underscores. PMAT creates the folder `my_agent`:

```text
my_agent/
├── .pmat/
│   ├── agent.toml
│   └── quality-gates.toml
├── Cargo.toml
├── README.md
├── src/
│   ├── main.rs
│   ├── agent/
│   ├── mcp/
│   └── quality/
└── tests/
    ├── deterministic.rs
    └── integration.rs
```

It is an MCP server on standard input and output with one example tool, `analyze`. Your logic goes into `src/agent/core.rs`, more tools go into `src/mcp/tools.rs`, and `src/mcp/server.rs` registers them.

```bash
cd my_agent
cargo test
cargo run
```

The project that 3.75.0 created did not compile. Create it again with 3.75.1.

### A State Machine, a Calculator

```bash
pmat scaffold agent --name my_machine --template state-machine
pmat scaffold agent --name my_calculator --template calculator
```

The state machine comes with states, transitions, invariants and tests for them. The calculator is the smallest example: one `main.rs`.

### A Hybrid Agent

A hybrid agent has a deterministic core and a wrapper for the part that is not deterministic. Both options are required:

```bash
pmat scaffold agent --name my_hybrid --template hybrid \
    --deterministic-core rules \
    --probabilistic-wrapper llm
```

The text of the two options is not used yet. The generated files are the same for every value.

### Look First, Then Write

```bash
pmat scaffold agent --name my_agent --template mcp-server --dry-run
```

```text
🔍 Dry run mode - would generate the following:
  Agent: my_agent
  Template: MCPToolServer
  Quality: Strict
  Output: my_agent
```

PMAT does not write into a folder that exists. `--output` names another folder. `--force` writes into the existing one, and since 3.75.1 every file it replaces is kept as `<file>.pmat-backup`.

### Quality Levels

`--quality` takes `standard`, `strict` (the default) or `extreme`. For the `mcp-server` template it chooses the limits in `.pmat/quality-gates.toml`:

| Level | Cyclomatic complexity | Cognitive complexity | Line coverage |
|---|---|---|---|
| `standard` | 20 | 15 | 70% |
| `strict` | 15 | 10 | 80% |
| `extreme` | 10 | 7 | 90% |

PMAT writes these limits, it does not check them by itself.

## WebAssembly

```bash
pmat scaffold wasm --name my_wasm
```

This creates a Rust library with a Makefile in `my_wasm/`, and a git repository with a pre-commit hook. `make test` works at once. To build the module you need the compiler target and the `wasm-bindgen` tool:

```bash
rustup target add wasm32-unknown-unknown
cargo install wasm-bindgen-cli
make wasm-full
```

## Sub-Agents for Claude Code

```bash
pmat scaffold create-subagent complexity-analyst
```

This writes a definition to `.claude/subagents`. Since 3.75.1, PMAT does not replace a definition that you have changed.

## What PMAT Refuses

Since 3.75.1 these exit with 2 and create nothing. Earlier versions ignored most of them, or said that everything was fine:

- `scaffold agent` with `--features`, `--interactive`, a template of your own, or a template name that does not exist
- `scaffold agent` with another `--quality` than `strict`, except for the template `mcp-server`
- `scaffold wasm` with `--framework pure-wasm`, `--features`, or another `--quality` than `strict`
- `scaffold validate-template`, which called every existing file valid

## Next Steps

- [Chapter 7: Quality Gates](ch07-00-quality-gate.md) - Automate quality enforcement
- [Chapter 4: Technical Debt Grading](ch04-01-tdg.md) - Quality measurement
- [Chapter 5: Analyze Suite](ch05-00-analyze-suite.md) - Code analysis tools
