# Chapter 4.2: TDG Enforcement System

<!-- DOC_STATUS_START -->
**Chapter Status**: ✅ Every command was run with the output shown

*Last updated: 2026-12-23*
*PMAT version: pmat 3.75.1*
<!-- DOC_STATUS_END -->

A grade from [Chapter 4](ch04-01-tdg.md) tells you how a file is today. This
chapter keeps it that way: you record the grades of a project in a *baseline*,
and compare later states with it, by hand, before each commit, or in CI.

## Record a Baseline

```bash
pmat tdg baseline create --output .pmat/tdg-baseline.json --path . --name before-refactoring
```

```
Creating TDG baseline...
   Path: .
   Output: .pmat/tdg-baseline.json
   Git context: no
   Name: before-refactoring
Analyzing files...
   ⚠ Skipped ./tests/area.rs: ./tests/area.rs: test-or-bench file: TDG does not grade test sources
✓ Analysis complete:
   Files analyzed: 5
   Files skipped: 1
   Average score: 97.4

Grade Distribution:
   A+:    4 ██████████████████████████████
   A:    1 ████████

✓ Baseline saved to: .pmat/tdg-baseline.json
```

`--output` is required. `--name` and `--with-git-context` add a label and the
commit to the file. `pmat tdg baseline list` shows the baselines below the
current directory.

The folder `.pmat/` has a `.gitignore` that covers everything in it. To share a
baseline there with your team, add it with `git add -f`, or write it to another
place.

## Compare With It

Suppose that somebody adds thirty nested conditions to `src/shapes.rs`:

```bash
pmat tdg baseline compare --baseline .pmat/tdg-baseline.json --path .
```

```
⚠️  Regressed: 1 files
   - ./src/shapes.rs: A+ (100.0) → B+ (80.3) [-19.7]
➡️  Unchanged: 4 files
```

This is a report: it exits 0 whatever it finds. Add `--fail-on-regression` for
a check. `--format json` is made for scripts.

## Fail on a Regression

```bash
pmat tdg check-regression --baseline .pmat/tdg-baseline.json --path . --fail-on-regression
```

```
🔍 Checking for quality regressions...
   ✅ Loaded baseline: 5 files
❌ 1 quality regression(s) detected

Error: Quality regression detected
```

| Option | Meaning |
|--------|---------|
| `--fail-on-regression` | exit with 1 when there is a regression. **Without it the command shows the regression and exits 0** |
| `--max-score-drop <N>` | how many points a file may lose (default 5) |
| `--allow-grade-drop` | a lower grade alone is not a regression |

It also exits with 1 when it cannot read the baseline. Since 3.75.1 it exits
with 5 when the folder has no file that TDG can grade, or none that is in the
baseline; before, it had compared nothing in that case and passed.

## Ask for a Minimum Grade

```bash
pmat tdg check-quality --path . --min-grade A
```

```
🔍 Checking quality thresholds...
❌ 1 file(s) below minimum grade threshold

Error: Quality violations detected
```

This one fails without a further option: 1 when a file is below the grade, 5
(since 3.75.1) when there is nothing to grade. `--fail-on-violation false` turns
it into a report.

An old project rarely has an A everywhere. Then ask it only of new files:

```bash
pmat tdg check-quality --path . --min-grade A --new-files-only --baseline .pmat/tdg-baseline.json
```

```
🔍 Checking quality thresholds...
✅ No new files added
```

## Accept a New State

When the lower grade is what you want, or when you have improved the code,
record the new state. The label stays:

```bash
pmat tdg baseline update --baseline .pmat/tdg-baseline.json --path .
```

```
Updating baseline...
   Baseline: .pmat/tdg-baseline.json
   Output: .pmat/tdg-baseline.json
   Name: before-refactoring
✓ Baseline updated successfully
```

## Check Each Commit

```bash
pmat hooks install --tdg-enforcement
```

```
Installing PMAT hooks with TDG enforcement...
✅ TDG enforcement hooks installed:
  - .git/hooks/pre-commit (TDG quality checks)
  - .git/hooks/post-commit (baseline auto-update)
```

The first commit after that also records a baseline, `.pmat/baseline.json`. On
each commit, the pre-commit hook

1. refuses staged Rust files that `rustfmt` would change,
2. compares the project with the baseline,
3. asks for a B+ or better in new files,
4. refuses staged Rust files of more than 500 lines that are new or have grown,
5. runs `bashrs` on staged shell scripts and Makefiles, if you have it.

There is nothing yet to compare the first commit with, so it skips steps 2 and 3.
Before 3.75.1 it skipped steps 4 and 5, too.

```
📊 Checking for quality regressions...
❌ 1 quality regression(s) detected

Error: Quality regression detected
❌ Quality regression detected - commit blocked
```

After each commit, the post-commit hook records the new state. If git tracks the
baseline, the hook also stages it for the next commit.

### Settings

The hook takes its settings from `.pmat/tdg-rules.toml`. PMAT does not create
that file; without it you get the values shown here:

```toml
[quality_gates]
mode = "strict"            # "warning" shows the findings and lets the commit through
max_score_drop = 5.0
allow_grade_drop = false

[baseline]
baseline_path = ".pmat/baseline.json"
auto_update_on_commit = true
```

They become part of the hook when it is installed. **After a change, run
`pmat hooks install --tdg-enforcement` again.** The previous hook is kept as
`pre-commit.pmat-backup`.

In warning mode the hook says what it found, and ends with

```
⚠️  Commit allowed, but 1 check(s) above found something or could not run
```

Up to 3.75.0 it said "No quality regressions detected" there, directly below
the regression. The hook changes only when you install it again, so do that
after the update. Three settings of this file are read and change nothing yet:
`min_grades`, `auto_update_on_merge` and `[ci_cd]`.

`pmat hooks uninstall` removes both hooks.

## In CI

Commit the baseline, and let the check fail the job:

```yaml
- name: Install PMAT
  run: cargo install pmat --locked
- name: No file may get worse
  run: pmat tdg check-regression --baseline tdg-baseline.json --path . --fail-on-regression
- name: New files start with an A
  run: pmat tdg check-quality --path . --min-grade A --new-files-only --baseline tdg-baseline.json
```

Use the same PMAT version for the baseline and for the check: a new version can
grade the same file differently.

## Summary

- `baseline create` records, `baseline compare` reports, `check-regression
  --fail-on-regression` and `check-quality` fail.
- `check-regression` without `--fail-on-regression` never fails because of a
  regression.
- The hooks take their settings when they are installed, not when they run.

## Next Steps

- [Chapter 4: Technical Debt Grading](ch04-01-tdg.md)
- [Chapter 5: Analyze Suite](ch05-00-analyze-suite.md)
