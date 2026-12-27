# MCP Server Setup

*Last updated: 2026-12-27*
*PMAT version: pmat 3.76.0*

## stdio

There is nothing to set up. The client starts `pmat --mode mcp` and talks to it through
the pipe. This prints the entry for a client that reads JSON:

```bash
pmat mcp config
```

```json
{
  "mcpServers": {
    "pmat": {
      "type": "stdio",
      "command": "pmat",
      "args": ["--mode", "mcp"],
      "env": { "MCP_VERSION": "1" }
    }
  }
}
```

## HTTP

```bash
export PMAT_MCP_HTTP_TOKEN="$(openssl rand -hex 24)"
pmat serve --transport http --port 8765
```

The server prints the line that registers it with Claude Code. Without the variable it
makes a token itself, but only for an address of the own machine. A token needs at least
16 characters.

Check that it runs, and ask for the tools:

```bash
curl -s http://127.0.0.1:8765/healthz

curl -sS http://127.0.0.1:8765/ \
  -H "Authorization: Bearer $PMAT_MCP_HTTP_TOKEN" \
  -H 'Content-Type: application/json' \
  -H 'Accept: application/json, text/event-stream' \
  -d '{"jsonrpc":"2.0","id":1,"method":"tools/list"}'
```

## When it does not work

| You see | Reason |
|---|---|
| 404 | The address is the root, `/`. There is no `/mcp` and no `/health`. |
| 401 | The token is missing or wrong. |
| 406 | The `Accept` header is missing. `curl -f` shows this as an empty line. |
| "not yet implemented", exit 2 | `--transport web-socket` and `http-sse` do not exist. |
| The first call takes long | `pmat` builds its index. `pmat index` does that before. |

For more output start the server with `--debug`.

## Next steps

- [MCP Tools](ch03-02-mcp-tools.md)
- [Claude Code Integration](ch03-03-claude-integration.md)
- [MCP Transports](ch03-04-mcp-transports.md)
