# Chapter 27: Quality-Driven Development (QDD)

<!-- DOC_STATUS_START -->
**Chapter Status**: ✅ 100% Working (6/6 examples)

| Status | Count | Examples |
|--------|-------|----------|
| ✅ Working | 6 | Run with PMAT 3.75.1 |
| ⚠️ Not Implemented | 0 | See "Refactoring" for what PMAT does not do |
| ❌ Broken | 0 | Known issues, needs fixing |
| 📋 Planned | 0 | Future roadmap features |

*Last updated: 2026-12-23*  
*PMAT version: pmat 3.75.1*  
*Test-Driven: `tests/ch14/test_qdd.sh`*
<!-- DOC_STATUS_END -->

`pmat qdd` has two commands that work. `validate` checks code against a set of limits, a quality profile. `create` writes a template for new Rust code.

> **Changed in 3.75.1.** Earlier versions of this chapter described more profiles, more commands, generated Python code and an MCP tool that PMAT never had. `pmat qdd refactor` replaced a working file with generated text that does not compile. It refuses now, see [Refactoring](#refactoring).

## Profiles

There are three profiles. `standard` is the default:

| Profile | Cyclomatic complexity | Coverage | TDG | TODO and FIXME comments |
|---|---|---|---|---|
| `extreme` | up to 5 | at least 90% | up to 3 | none allowed |
| `standard` | up to 10 | at least 80% | up to 5 | none allowed |
| `relaxed` | up to 20 | at least 60% | up to 10 | allowed |

Another name, for example `enterprise`, is refused with exit code 2.

## Check Code Against a Profile

The path goes after `--path` (or `-p`). It can be a file or a folder:

```bash
pmat qdd validate --path . --profile standard
```

```text
Validation Summary:
✗ FAILED
  complexity: ./src/lib.rs::deep has cyclomatic complexity 25, over the limit of 10 (7 file(s) analysed)
  technical debt: no self-admitted technical debt found
  coverage: min 80% required; coverage needs an instrumented test run (cargo llvm-cov), which this command does not perform
  tdg: max 5 allowed; run `pmat tdg` — this command does not compute TDG
```

Read the last two lines with care. This command measures the complexity and the debt comments. It does not measure coverage or TDG, and says so. For that reason the best result it can give is `INCOMPLETE`, not a pass:

```text
Validation Summary:
⚠ INCOMPLETE
  complexity: worst function clean/src/lib.rs::area at cyclomatic 1, within 10 (1 file(s) analysed)
  technical debt: no self-admitted technical debt found
```

### In a Script

Without `--strict`, the command exits with 0 even when a check failed. With `--strict` it exits with 1 when a check failed, and also when one was not measured. Coverage and TDG are never measured here, so `--strict` always exits with 1. In CI, read the JSON instead:

```bash
# Fails when a limit was broken, and names it
pmat qdd validate --path . --format json --output qdd.json
jq -e '.violations == []' qdd.json
```

`.checks` has one entry for each check, with `passed`, `failed` or `not measured`. The other formats are `summary` (the default), `detailed` and `markdown`.

If you want one command that stops a build, `pmat quality-gate --fail-on-violation` or `pmat verify` is the better choice.

## Create a Template

`create` takes no bare words, only options. Inputs are written as `type:name`:

```bash
pmat qdd create \
    --code-type function \
    --name add_numbers \
    --purpose "Add two numbers" \
    --input "i32:a" \
    --input "i32:b" \
    --output i32
```

A part of the output:

```text
  ⚠ Template only: the generated body is `todo!()` — nothing is implemented yet
  Template complexity (estimated): 1 (keyword heuristic over the template)
  Coverage: not measured (no tests were executed)
  TDG Score: not measured

Generated Code:
/// Add two numbers
...
pub fn add_numbers(a: i32, b: i32) -> Result<i32> {
    // Implementation placeholder
    todo!("Implementation needed")
}
```

You get the signature, a doc comment and the frame of a test. You write the function and the real tests. The numbers in the output are estimates for the template, not measurements of your code.

`--code-type` is `function` (the default), `module`, `service` or `test`. The name goes into the code as you wrote it, so it has to be a valid Rust name: `add_numbers`, not `add-numbers`.

`--output` is the type that the function returns. To write files, use `--output-file` (or `-o`):

```bash
pmat qdd create --name add_numbers --purpose "Add two numbers" \
    --input "i32:a" --input "i32:b" --output i32 \
    --output-file add.rs
```

```text
✓ Generated code written to: add.rs
✓ Generated documentation written to: add.md
```

`add.rs` is replaced if it exists. Its documentation gets a free name, for example `add.doc1.md`, when there is an `add.md` already. Up to 3.75.0, `add.md` was replaced without a word.

## Refactoring

Since 3.75.1, `pmat qdd refactor` exits with 2 and changes nothing:

```text
Error: `pmat qdd refactor` is not implemented: src/lib.rs was not read or changed.
`pmat analyze complexity --file src/lib.rs` names the functions to simplify, and
`pmat qdd validate --path src/lib.rs` checks the file against a quality profile.
```

[Chapter 20](ch20-00-refactor.md) shows how to find the function, change it yourself and check the result:

```bash
pmat analyze complexity --file src/lib.rs
```

## Summary

- `pmat qdd validate` checks complexity and debt comments against one of three profiles. It does not measure coverage or TDG.
- `pmat qdd create` writes a template. You write the code.
- `pmat qdd` does not refactor code.

## Next Steps

- [Chapter 4: Technical Debt Grading (TDG)](ch04-01-tdg.md)
- [Chapter 20: Refactoring with PMAT](ch20-00-refactor.md)
