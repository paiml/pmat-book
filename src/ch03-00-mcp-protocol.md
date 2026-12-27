# Chapter 3: MCP Protocol

*Last updated: 2026-12-27*
*PMAT version: pmat 3.76.0*

The Model Context Protocol (MCP) lets an AI agent call programs. `pmat` is such a
program: the agent asks for the complexity of a file, gets measured numbers, and does
not have to guess.

| | |
|---|---|
| Tools | 21, listed in [MCP Tools](ch03-02-mcp-tools.md) |
| Protocol | JSON-RPC 2.0, MCP version 2024-11-05 |
| Transports | stdio, and streamable HTTP with a token |
| Not served | resources, prompts, sampling, WebSocket, SSE |

> Up to 2026-12-27 this chapter described tools and client code that never worked with
> this server, and an HTTP address without a token. If you copied something from it,
> take it from here again.

## Start in one minute

```bash
cargo install pmat
claude mcp add --scope user pmat -- pmat --mode mcp
```

Then ask Claude: "Which functions in `src` are the most complex?" It calls
`analyze_complexity`.

`pmat mcp connect` prints every other way to connect, with the exact commands.

## Which transport

| | stdio | HTTP |
|---|---|---|
| Command | `pmat --mode mcp` | `pmat serve --transport http` |
| Who starts it | the client | you |
| Token | none | needed |
| Take it for | an agent on the same machine | a shared server, or a client that cannot start programs |

Both have the same 21 tools, from the same code.

## Errors

A wrong tool name, a missing argument and an argument of the wrong type all give the
code `-32602`. Read the message to tell them apart. Real answers are in
[Chapter 15](ch15-00-mcp-tools.md#error-shapes).

## In this chapter

- [MCP Server Setup](ch03-01-mcp-setup.md)
- [MCP Tools](ch03-02-mcp-tools.md)
- [Claude Code Integration](ch03-03-claude-integration.md)
- [MCP Transports](ch03-04-mcp-transports.md): ports, tokens and headers in detail
