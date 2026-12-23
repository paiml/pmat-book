# Chapter 20: Refactoring with PMAT

<!-- DOC_STATUS_START -->
**Chapter Status**: ✅ 100% Working (7/7 examples)

| Status | Count | Examples |
|--------|-------|----------|
| ✅ Working | 7 | Run with PMAT 3.75.1 on the sample file below |
| ⚠️ Not Implemented | 0 | See "Commands that refuse" for what PMAT does not do |
| ❌ Broken | 0 | Known issues, needs fixing |
| 📋 Planned | 0 | Future roadmap features |

*Last updated: 2026-12-23*  
*PMAT version: pmat 3.75.1*
<!-- DOC_STATUS_END -->

PMAT does not rewrite your functions. It names the ones that are worth rewriting, splits files that are too long, finds leftover files, and checks the result. You, or your coding agent, make the change.

> **Changed in 3.75.1.** Earlier versions of this chapter described an AI engine, interactive sessions, checkpoints and an HTTP server. None of them exists. Up to 3.75.0, `pmat refactor auto`, `serve` and `interactive` printed results that nothing had computed, and exited with 0. They refuse now, see [Commands that refuse](#commands-that-refuse).

## The Loop

1. `pmat analyze complexity` names a function that is too complex.
2. You simplify that one function.
3. `pmat verify` runs the checks and the tests.
4. Commit, and take the next function.

## Find the Function

The examples use this file, `src/lib.rs`:

```rust
/// A discount in percent.
pub fn discount(total: u32, member: bool, coupon: u32) -> u32 {
    if total > 100 {
        if member {
            if coupon > 0 {
                if coupon > 20 {
                    return 30;
                } else {
                    return 10 + coupon;
                }
            } else {
                return 10;
            }
        } else if coupon > 0 {
            if coupon > 20 {
                return 20;
            } else {
                return coupon;
            }
        }
    } else if member {
        if coupon > 5 {
            return 5;
        }
    }
    0
}
```

```bash
# Functions with a cyclomatic complexity above 8
pmat analyze complexity --max-cyclomatic 8
```

A part of the output:

```text
Issues Found

  Errors: 2

  discount (src/lib.rs:2) - Cyclomatic 9 > 8
  discount (src/lib.rs:2) - Cognitive 43 > 30
```

Cyclomatic complexity counts the paths through the function. Cognitive complexity also counts how deep they are nested, so it shows better that this function is hard to read.

For a script, use JSON. The findings are in `.violations`:

```bash
pmat analyze complexity --max-cyclomatic 8 --format json
```

## Check the Change

After the change, run the checks. This needs a git repository, because the complexity check looks at the files you changed:

```bash
pmat verify
```

`pmat verify` runs five stages: format, complexity, debt markers, clippy and tests. It exits with 1 when one of them fails. When there was nothing to measure, for example because no Rust file has changed, it says `n/a` and does not call that a pass.

## Split a Long File

```bash
# A split plan for every file of more than 60 lines
pmat split --auto --max-lines 60
```

```text
Split Plan: src/lib.rs
  Lines: 93    Clusters: 1    Lines left in the file: 18
  [1] lib_helpers.rs (L10-L85, 1 items)
      fn deep

Plan only, no file was changed. Add --execute to write it.
```

With `--execute`, PMAT writes the new files and leaves an `include!` line in the old one. Run `cargo check` after it. [Chapter 57](ch57-00-file-split.md) has the details.

## Remove Leftover Files

`pmat refactor docs` finds temporary scripts, old status files and build artifacts. Always look at the list first:

```bash
pmat refactor docs --dry-run
```

```text
- **Files Scanned**: 10
- **Cruft Files Found**: 3

- ./x.mmd
- ./optimization_state.json
- ./fix-auth-TEMP.sh
```

Up to 3.75.0 the report gave only the number of files, not their names.

`pmat refactor docs --auto-remove` deletes them. Since 3.75.1 it always keeps a backup and prints where.

## Check One Markdown File

This is the one part of `pmat refactor auto` that works. It checks the headers, the languages of code blocks and the links to files, and changes nothing:

```bash
pmat refactor auto --file README.md
```

```text
📊 Found 0 quality issues in markdown
No issue found (checked: headers, languages of code blocks, links to files)
```

## Commands That Refuse

Since 3.75.1, these commands exit with 2. They read and change nothing, and name the commands that help instead:

- `pmat refactor auto` without a Markdown file
- `pmat refactor serve`
- `pmat refactor interactive`
- `pmat refactor status`
- `pmat refactor resume`

```text
Error: `pmat refactor auto` is not implemented: nothing was read or changed.
`pmat analyze complexity` names the functions to simplify,
`pmat analyze satd` finds TODO and FIXME comments, and
`pmat verify` checks the project after a change.
```

If a script or a CI job of yours calls one of them, it fails now. Before, it passed without a check. Replace the call with `pmat analyze complexity` or `pmat verify`.

## Summary

- `pmat analyze complexity` finds the function, you change it, `pmat verify` checks it.
- `pmat split --auto` splits long files, and shows its plan first.
- `pmat refactor docs --dry-run` lists leftover files.
- PMAT has no command that rewrites functions for you.
