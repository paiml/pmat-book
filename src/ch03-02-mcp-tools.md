# MCP Tools

*Last updated: 2026-12-27*
*PMAT version: pmat 3.76.0*

The server has 21 tools. This page says which one to take; their arguments and real
answers are in [Chapter 15](ch15-00-mcp-tools.md). Both lists come from `tools/list`.

> Up to 2026-12-27 this page described 25 tools, such as `validate_documentation`,
> `semantic_search`, `deep_wasm_analyze` and `mutation_test`. The server has five of
> them: `quality_gate` and the four `pmat_*` tools. What you may be looking for:
>
> | Not a tool | Use |
> |---|---|
> | `validate_documentation`, `check_claim` | `pmat validate-readme` |
> | `analyze_technical_debt`, `get_quality_recommendations` | `quality_gate`, or `pmat tdg` |
> | `semantic_search`, `find_similar_code` | `pmat_query_code`, `pmat_find_similar` |
> | `cluster_code`, `analyze_topics` | nothing |
> | `deep_wasm_*` | `pmat analyze deep-wasm` |
> | `analyze_java`, `analyze_scala` | `analyze_complexity`, which reads both |
> | `mutation_test` | `cargo mutants` |
> | `analyze`, `transform`, `validate`, `orchestrate` | nothing |

## Search the code

| Tool | Answers |
|---|---|
| [`pmat_query_code`](ch15-00-mcp-tools.md#pmat_query_code) | Find functions by a question in plain words |
| [`pmat_get_function`](ch15-00-mcp-tools.md#pmat_get_function) | One function: source, complexity, callers |
| [`pmat_find_similar`](ch15-00-mcp-tools.md#pmat_find_similar) | Functions like a given one |
| [`pmat_index_stats`](ch15-00-mcp-tools.md#pmat_index_stats) | What the index holds, and how old it is |

The first call builds an index in `.pmat/`; the later ones use it. `pmat_query_code` returns the ids that the next two want. An id that fits several functions is refused, with a list of them.

## Analyze

| Tool | Answers |
|---|---|
| [`analyze_complexity`](ch15-00-mcp-tools.md#analyze_complexity) | Cyclomatic and cognitive complexity |
| [`analyze_big_o`](ch15-00-mcp-tools.md#analyze_big_o) | Estimated growth of the running time |
| [`analyze_dead_code`](ch15-00-mcp-tools.md#analyze_dead_code) | Functions, types and modules that nothing uses |
| [`analyze_satd`](ch15-00-mcp-tools.md#analyze_satd) | `TODO`, `FIXME` and `HACK` in comments |
| [`analyze_dag`](ch15-00-mcp-tools.md#analyze_dag) | Graph of calls, imports or inheritance |
| [`analyze_deep_context`](ch15-00-mcp-tools.md#analyze_deep_context) | All of the main analyses in one report |
| [`analyze_hardcoded_paths`](ch15-00-mcp-tools.md#analyze_hardcoded_paths) | Paths that exist on one machine only |
| [`analyze_reachability`](ch15-00-mcp-tools.md#analyze_reachability) | Rust files that no crate compiles |
| [`analyze_vacuous_tests`](ch15-00-mcp-tools.md#analyze_vacuous_tests) | Tests that cannot fail |

## Judge

| Tool | Answers |
|---|---|
| [`quality_gate`](ch15-00-mcp-tools.md#quality_gate) | All checks of `pmat quality-gate`, with a score |
| [`quality_check_content`](ch15-00-mcp-tools.md#quality_check_content) | Grade a text that is not saved yet |
| [`quality_proxy`](ch15-00-mcp-tools.md#quality_proxy) | Write a file only if it passes |
| [`proof_status`](ch15-00-mcp-tools.md#proof_status) | Level of the contracts, from `pv` |

`quality_gate` judges files on disk. `quality_check_content` judges text before it is written, and writes nothing. `quality_proxy` writes the file if it passes. `proof_status` needs `pv` (`cargo install aprender-contracts-cli`); without it the answer is `not_measured`, never a made-up level.

## Describe and plan

| Tool | Answers |
|---|---|
| [`generate_context`](ch15-00-mcp-tools.md#generate_context) | Tree of files and functions for a prompt |
| [`context_summary`](ch15-00-mcp-tools.md#context_summary) | Number of files and lines |
| [`git_operation`](ch15-00-mcp-tools.md#git_operation) | State of a git working tree |
| [`pdmt_deterministic_todos`](ch15-00-mcp-tools.md#pdmt_deterministic_todos) | A task list from a list of requirements |

## Read an answer

The result is JSON in a string, in `content[0].text`: parse it twice. Look for
`not_measured` first. A check in that list did not run, so nothing follows from it.

## Next steps

- [Set up the server](ch03-01-mcp-setup.md)
- [Connect Claude](ch03-03-claude-integration.md)
- [Chapter 15: every argument, with real answers](ch15-00-mcp-tools.md)
