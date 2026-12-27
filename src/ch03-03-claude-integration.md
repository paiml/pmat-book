# Claude Code Integration

*Last updated: 2026-12-27*
*PMAT version: pmat 3.76.0*

## Claude Code

```bash
claude mcp add --scope user pmat -- pmat --mode mcp
claude mcp list
```

For everybody who works on a project, put the output of `pmat mcp config` in a file
`.mcp.json` in its root and commit it.

## Claude Desktop

Put the output of `pmat mcp config` in `claude_desktop_config.json`, then start Claude
Desktop again. If it does not find `pmat`, write the whole path in `command`; the
command `which pmat` prints it.

## What to ask

| You say | Tool |
|---|---|
| "Where do we check the password?" | `pmat_query_code` |
| "Which functions in `src` are the most complex?" | `analyze_complexity` |
| "Is there code that nothing uses?" | `analyze_dead_code` |
| "Which of our tests cannot fail?" | `analyze_vacuous_tests` |
| "Does this project pass the quality gate?" | `quality_gate` |

Name the folder or the file. "Check my code" makes the agent guess.

An agent that can run commands can also use the command line, which has more than the
server: `pmat tdg`, `pmat validate-readme`, `pmat query`.

## Check code before it is written

With `quality_check_content` the agent sends the new text of a file and gets a verdict;
nothing is written. `quality_proxy` writes the file, but only if it passes.

## When Claude does not see the tools

1. `claude mcp list` has to show `pmat` as connected.
2. `pmat --version` has to work in the same shell.
3. Start Claude again after a change of the settings.

## Next steps

- [MCP Tools](ch03-02-mcp-tools.md)
- [Chapter 15: every argument, with real answers](ch15-00-mcp-tools.md)
