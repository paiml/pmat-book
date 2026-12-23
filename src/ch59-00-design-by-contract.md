# Chapter 59: Design by Contract for Work Items

The `pmat work` system implements Meyer's Design by Contract (DbC) to enforce quality during development. Every work item carries a **contract** — a set of falsifiable claims organized into preconditions, invariants, and postconditions that must hold throughout the work lifecycle.

## Overview

Traditional ticket systems track *what* to do. Design by Contract tracks *what must remain true* while you do it:

```
┌─────────────────────────────────────────────────────────┐
│                    Work Contract                        │
├────────────┬─────────────────┬──────────────────────────┤
│  REQUIRE   │   INVARIANT     │         ENSURE           │
│ (before)   │  (throughout)   │        (after)           │
├────────────┼─────────────────┼──────────────────────────┤
│ Compiles   │ No new warnings │ Coverage ≥ 85%           │
│ Tests pass │ No SATD added   │ TDG grade ≥ baseline     │
│ Clean git  │ Files < 500 LOC │ All tests pass           │
│            │                 │ Complexity ≤ threshold   │
└────────────┴─────────────────┴──────────────────────────┘
```

## Quick Start

```bash
# Start work with a contract (auto-detects profile)
pmat work start PMAT-123

# Start with a specific profile
pmat work start PMAT-123 --profile rust

# Start with the strict PMAT profile
pmat work start PMAT-123 --profile pmat

# Exclude specific claims
pmat work start PMAT-123 --without coverage --without complexity

# Run a checkpoint (tests invariants)
pmat work checkpoint PMAT-123

# Complete work (tests all postconditions)
pmat work done PMAT-123
```

## Contract Profiles

Profiles determine which claims are included in a contract.

`--without` takes the names in these tables, with or without the first part:
`coverage` is `ensure.coverage`.

### Universal Profile (6 claims)

The smallest profile. It is made for projects with a `Cargo.toml` too: without
one, `require.compiles` fails, and nobody evaluates `invariant.compiles`.

| Claim | Meaning |
|-------|---------|
| `require.compiles` | there is a `Cargo.toml` |
| `require.tests_exist` | at least one test exists (not checked by `work start`) |
| `invariant.compiles` | `cargo check` passes |
| `invariant.file_size` | no changed file has more than 500 lines |
| `ensure.tests_pass` | all tests pass (the quality gates run those of the changed modules, `--skip-quality` leaves them out) |
| `ensure.git_sync` | all changes are pushed |

### Rust Profile (14 claims)

The claims of the universal profile and:

| Claim | Meaning |
|-------|---------|
| `invariant.lint` | clippy passes |
| `invariant.complexity` | no function has a complexity above 20 |
| `ensure.no_regression` | no test fails that passed before |
| `ensure.coverage` | the coverage is at least 95% |
| `ensure.differential_coverage` | the changed lines are covered |
| `ensure.supply_chain` | no dependency has a known vulnerability |
| `ensure.examples_compile` | all examples compile and run |
| `ensure.tdg_regression` | the TDG score is not below the baseline |

### PMAT Profile (25 claims)

The strictest profile, used for the development of PMAT. The claims of the Rust
profile and:

| Claim | Meaning |
|-------|---------|
| `require.manifest_integrity` | no file of the baseline is missing |
| `require.meta_falsification` | the falsifier finds a planted defect |
| `invariant.satd` | no new TODO, FIXME or HACK |
| `invariant.dead_code` | no new dead code |
| `invariant.fix_chain` | no long chain of fixes of fixes |
| `ensure.coverage_gaming` | nobody excluded code to raise the coverage |
| `ensure.spec_quality` | the specification reaches its score |
| `ensure.book_validation` | the book of PMAT validates |
| `ensure.per_file_coverage` | every file has a coverage of at least 95% |
| `ensure.variant_coverage` | all match arms are tested |
| `ensure.cross_crate_parity` | the tests across crates pass |

## The Meyer Triad

### Require (Preconditions)

`pmat work start` looks for the `Cargo.toml` of `require.compiles`. It says so
when it does not check a precondition, and it warns, but still starts the work,
when one is violated:

```bash
$ pmat work start T-1 --profile universal
...
   🔍 Evaluating 2 require clause(s)...
      ✓  require.compiles: Cargo.toml exists
      - require.tests_exist: At least one test exists, not checked here
   ✓ 1 of 2 require clauses checked, none violated
```

### Invariant (Maintained Throughout)

Checked at every checkpoint (`pmat work checkpoint`), and once more by
`pmat work complete`:

```bash
$ pmat work checkpoint FAST-1
🔍 Running invariant checkpoint for: FAST-1

  [invariant.compiles] ✓ Compiles successfully
  [invariant.file_size] ✓ All changed files within 500 line limit
  [invariant.lint] ✓ Lint clean
  [invariant.complexity] - No function exceeds complexity 20: not evaluated here, `pmat work complete` tests it as a claim

✓ Checkpoint recorded. 3 of 4 invariants evaluated, none violated.
```

A checkpoint exits with 0 also when an invariant is violated:

```bash
$ pmat work checkpoint T-1
  [invariant.compiles] ✓ Compiles successfully
  [invariant.file_size] ✗ 1 file(s) exceed 500 lines: src/long.rs: 600 lines

⚠ 1 invariant(s) violated. Fix before completion.
```

### Ensure (Postconditions)

Checked by `pmat work complete` (or `pmat work done`). A violated one blocks, and
so does one that nobody could measure:

```bash
$ pmat work complete FAST-1
...
[6/13] No function exceeds complexity 20
      Falsification: Analyzing function complexity... 1 function(s) exceed complexity 20: deep (72)
      Result: FAILED
...
❌ FALSIFICATION RESULT: BLOCKED (4 failure(s), 0 not measured, 0 warning(s))

Must be fixed or measured:
  - [4] Total coverage >= 95%: 66.7% < 95.0% threshold
  - [6] No function exceeds complexity 20: 1 function(s) exceed complexity 20: deep (72)
  - [7] No vulnerable dependencies added: supply chain check failed: cargo deny check failed (cached 0 min ago)
  - [9] All changes pushed: branch has no upstream (nothing pushed), 1 uncommitted file(s): docs/roadmaps/roadmap.yaml
```

See [Chapter 34](ch34-00-workflow-management.md) for the other options of this
command.

## Subcontracting

When reworking a ticket across iterations, postconditions can only **strengthen** (Liskov Substitution Principle):

```bash
# First iteration: coverage target 85%
pmat work start PMAT-789 --iteration 1
pmat work done PMAT-789

# Second iteration: coverage must be ≥ 85% (inherited)
# Can strengthen to 90%, cannot weaken to 80%
pmat work start PMAT-789 --iteration 2

# With a limit of 80% this fails:
# Error: iteration 2 must not ask for less than iteration 1: postcondition weakened: ensure.coverage
```

The limits come from `[dbc.thresholds]` in `.pmat-work/config.toml`. Leaving out a
claim of the iteration before, with `--without` or a smaller profile, fails as
well. Up to 3.75.0 PMAT named the violation and started the work all the same.

## Stack Manifests

A file `.dbc-stack.toml` in the project chooses the claims for a tool stack:

```toml
[stack]
name = "web"
version = "1.0.0"
extends = "universal"   # or "rust", "pmat"

[[ensure]]
id = "npm-audit"
description = "No critical vulnerabilities"
check = "npm audit --audit-level=critical"
```

**PMAT does not run the commands of such claims yet.** Up to 3.75.0 it counted
them as "checked at completion" and never tested them. Since 3.75.1
`pmat work start` refuses them with exit code 2. Leave the claim out with
`--without npm-audit`, or choose a profile with `--profile`, and run the command
in your CI instead. A file without claims of its own works,
and one that PMAT cannot read is an error (exit code 4).

## Rescue Protocol

When `pmat work complete` stops, PMAT can print what to do about each failed
claim. It never changes code, and it does not test the claim again:

```
🚑 Rescue Protocol (DbC §6.2):
   [Total coverage >= 95%] Strategy: CoverageGapAnalysis
      Coverage gap analysis: scan for uncovered functions in modified files
      → Run: pmat query --coverage-gaps --limit 10
      → Write tests targeting uncovered functions
      → Re-run: pmat work complete <id>
      📋 Rescue record: ./.pmat-work/T-1/rescue/rescue-7236bec4-….json
```

It is on for the PMAT profile. For the other profiles, switch it on in
`.pmat-work/config.toml` with `[dbc.rescue]` and `enabled = true`. When a work
item has three records, it only prints
`Rescue attempt limit reached (3/3). Manual resolution required.`

| Failed claim | Command in the advice |
|--------------|------------------------|
| Coverage | `pmat query --coverage-gaps --limit 10` |
| Complexity | `pmat analyze complexity` |
| TDG | `pmat five-whys "TDG regression"` |
| SATD | `pmat analyze satd` |
| Dead code | `pmat analyze dead-code` |
| Supply chain | `cargo audit` |
| Pushed changes | `git push origin HEAD` |

## Contract Quality

The `--without` flag excludes claims from a contract. Contract quality tracks what percentage of applicable claims are active:

```bash
$ pmat work start FAST-1 --without coverage --without complexity
...
   require:   2 clauses (checked at start)
   invariant: 3 clauses (checked at each checkpoint)
   ensure:    7 clauses (checked at completion)
   excluded:  2 claims (via --without)
   quality:   86% (Strong) [12/14]
   --without coverage
   --without complexity
```

`coverage` stands for `ensure.coverage`. A name that does not exist is an error,
and the message lists the names that do. Up to 3.75.0 only the long names worked:
the short ones were printed as excluded, and tested all the same.

Quality ratings:
- **Excellent**: ≥ 90% claims active
- **Strong**: ≥ 75%
- **Adequate**: ≥ 50%
- **Weak**: < 50%

## Contract Scoring (v1.2.0)

Every contract receives a **5-dimension quality score** adapted from provable-contracts:

```bash
# Score a work contract
pmat work score PMAT-123

# Score with minimum threshold (CI/CD mode)
pmat work score PMAT-123 --min-score 0.60

# JSON output for automation
pmat work score PMAT-123 --format json
```

### Scoring Dimensions

| Dimension | Weight | What it measures |
|-----------|--------|------------------|
| spec_depth | 0.20 | How comprehensive are the contract clauses? |
| falsification | 0.25 | What fraction of claims have been verified? |
| invariant_health | 0.25 | Invariant pass rate across checkpoints |
| subcontracting | 0.10 | Monotonic postcondition strengthening |
| traceability | 0.20 | Coverage of require/ensure/invariant triad |

### Grade Scale

| Grade | Score Range |
|-------|------------|
| A | >= 0.90 |
| B | >= 0.75 |
| C | >= 0.60 |
| D | >= 0.40 |
| F | < 0.40 |

## DBC Lint Rules (v1.2.0)

13 lint rules validate contract health, modeled after provable-contracts PV-* rules:

| Rule ID | Severity | Description |
|---------|----------|-------------|
| DBC-VAL-001 | Warning | Missing preconditions (require empty) |
| DBC-VAL-002 | Error | Missing postconditions (ensure empty) |
| DBC-VAL-003 | Warning | Missing invariants (invariant empty) |
| DBC-VAL-004 | Error | Empty claim hypothesis |
| DBC-AUD-001 | Warning | Postcondition without falsification test |
| DBC-AUD-002 | Info | Invariant without checkpoint evaluation |
| DBC-AUD-003 | Info | Claim defined but never verified |
| DBC-SCR-001 | Error | Contract score below threshold |
| DBC-SCR-002 | Warning | More than 30% of claims excluded |
| DBC-PRV-001 | Error | Subcontracting violation detected |
| DBC-DRF-001 | Warning | Contract drift exceeds bound |
| DBC-TRD-001 | Warning | Quality trend declining |
| DBC-TRD-002 | Info | Rescue success rate below 50% |

Rules run in 5 sequential gates: validation, audit, score, provability, drift/trend.

## Drift Detection (v1.2.0)

Based on the ABC drift bounds theorem (arXiv:2602.22302):

- **alpha** (drift rate): Increases with time since last checkpoint
- **gamma** (recovery rate): Increases with checkpoint frequency
- **D\*** = alpha / gamma: Bounded drift (lower is better)
- **Staleness**: Contracts without a checkpoint for >24h are flagged

Drift metrics are computed at every checkpoint and stored with the checkpoint record.

## Trend Tracking (v1.2.0)

Quality trend tracking uses a 7-snapshot rolling window:

- Each `pmat work checkpoint` records a trend snapshot
- Rolling average score is computed over the last 7 snapshots
- **Drift detection**: >5% drop from rolling average triggers a warning (DBC-DRF-001)
- Trend direction: improving, stable, or declining

```bash
# View trend data in the score report
pmat work score PMAT-123
```

## Lint Configuration (v1.2.0)

Per-project lint configuration via `.pmat-work/dbc-lint.toml`:

```toml
# Score threshold for CI/CD
min_score = 0.60

# Promote all warnings to errors
strict = false

# Per-rule severity overrides
[lint.rules]
DBC-AUD-003 = "error"     # Promote to error
DBC-SCR-002 = "off"       # Disable this rule

# Suppress rules entirely
[lint.suppress]
rules = ["DBC-AUD-002"]

# Trend tracking
[lint.trend]
enabled = true
retention_days = 90
drift_threshold = 0.05
```

**Strict mode** promotes all warnings to errors — useful for CI/CD pipelines where any finding should block the build.

**Rule suppression** completely silences a rule. Unlike severity override to "off", suppressed rules don't appear in SARIF output.

## Codebase-Level Scoring (v1.2.0)

Aggregate quality metrics across all active work contracts:

```bash
# Portfolio quality score
pmat work codebase-score

# JSON output for dashboards
pmat work codebase-score --format json
```

Codebase scoring dimensions:
- **Contract coverage**: fraction of contracts scoring >= C (0.60)
- **Mean score**: average quality across all contracts
- **Lint pass rate**: fraction of contracts with zero lint errors
- **Mean drift**: average drift bound (lower is better)
- **Composite**: 40% mean_score + 25% coverage + 20% lint_pass + 15% freshness

## Configuration

PMAT reads the settings of the contracts from `.pmat-work/config.toml`:

```toml
[dbc]
profile = "rust"            # or "universal", "pmat", "custom" (with claims = [...])

[dbc.thresholds]
coverage_pct = 80.0
max_complexity = 25
max_file_lines = 700

[dbc.rescue]
enabled = true
```

`pmat work start --profile rust` writes the profile into this file.

Up to 3.75.0 the thresholds were shown in the contract, but
`pmat work complete` tested the built-in ones: 95% coverage, complexity 20 and
500 lines. Since 3.75.1 it tests yours, and `pmat work start` refuses a file
that it cannot use (exit code 4).

## Running the Example

```bash
cargo run --example dbc_contract_demo
```

This demonstrates all DbC concepts programmatically: Meyer's triad, subcontracting validation, stack manifest parsing, contract quality scoring, command security restrictions, 5-dimension scoring, ABC drift bounds, 13-rule lint gate, lint configuration, trend tracking, codebase-level scoring, and runtime violation tracking.

## Specification

Full specification: [`docs/specifications/dbc.md`](https://github.com/paiml/paiml-mcp-agent-toolkit/blob/master/docs/specifications/dbc.md)

Based on:
- Meyer, B. (1997). *Object-Oriented Software Construction*, 2nd ed. Prentice Hall.
- Popper, K. (1959). *The Logic of Scientific Discovery*. Routledge.
- Liskov, B. (1987). "Data Abstraction and Hierarchy." *OOPSLA*.
- ABC Drift Bounds (arXiv:2602.22302). Contracts with recovery rate gamma > alpha bound drift to D* = alpha/gamma.
