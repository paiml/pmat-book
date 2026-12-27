# Chapter 36: PMAT Oracle

`pmat oracle` runs `cargo build`, `cargo clippy` and `cargo test` on a Rust project and counts what they report. It changes no file.

> **Changed in 3.76.0.** `pmat oracle fix` is gone. It never fixed anything: no
> part of PMAT proposes a fix. Up to 3.75.0 it ran `cargo` again and again and
> exited 0. Earlier versions of this chapter described applied fixes, confidence
> values, clusters of defects and a file `.pmat-oracle.toml`. None of them exists.

## The State of a Project

```bash
pmat oracle status
```

For a library with one unused variable and one `return` that is not needed:

```text
=== Project Quality Status ===

Test Coverage:     not measured (target: ≥95.0%)
Mutation Score:    not measured (target: ≥85.0%)
Compiler Errors:   0 (target: ≤0)
Clippy Warnings:   2 (target: ≤0)
Test Failures:     0 (target: ≤0)
TDG Score:         not measured (target: ≥95.0)
Rust Project Score: not measured (target: ≥90)

❌ NOT CONVERGED - Remaining issues:
   - Clippy warnings: 2 > 0
   - test coverage: not measured
```

The list goes on with each value that was not measured. A value that nobody measured never counts as reached.

`pmat oracle status` exits with 0 also when a target is missed. For a CI job, read the output, or use [`pmat verify`](ch07-00-quality-gate.md), which exits with 1.

## Only the Counts

```bash
pmat oracle single --format json
```

```json
{
  "iteration": 1,
  "defects_found": 2,
  "defects_fixed": 0,
  "defects_skipped": 2,
  "converged": false
}
```

`defects_fixed` is always 0.

## Options

| Option | Commands | Meaning |
|--------|----------|---------|
| `-p, --path <PATH>` | `status`, `single` | the project, by default the current folder |
| `-f, --format <FORMAT>` | `status`, `single` | `text` (default), `json` or `markdown` |
| `-o, --output <FILE>` | `single` | write to a file |

## See Also

- [Chapter 4: Technical Debt Grading (TDG)](ch04-01-tdg.md)
- [Chapter 7: Quality Gates](ch07-00-quality-gate.md)
- [Chapter 33: Rust Project Score](ch33-00-rust-project-score.md)
