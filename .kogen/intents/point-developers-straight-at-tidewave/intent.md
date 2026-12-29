# Point developers straight at tidewave

Slug: point-developers-straight-at-tidewave
Model: not applicable — the request is the whole contract
Acceptance:

## Feasibility

- none

## Source comparison

- addressed: the request below is the whole contract, quoted unchanged.

## Request

### point-developers-straight-at-tidewave

### Problem
`README.md` and `context/development.md` send developers to `elixirdrops.net/d/UAo4BtYi`, which installs `tidewave-ai/mcp_proxy_rust`. That repository is archived. No proxy is needed: the app already mounts Tidewave in development, and the locked Tidewave 0.3.2 serves MCP over SSE at `/tidewave/mcp`.

### Need
Both files drop the link and the proxy, and give the direct connection for a running `mix phx.server`: the SSE address `http://localhost:4000/tidewave/mcp`, with the example `claude mcp add --transport sse tidewave http://localhost:4000/tidewave/mcp`. `context/development.md` no longer calls Tidewave an MCP proxy. No code or dependency changes.

### Acceptance
Run from the repository root. It fails today.

```sh
! grep -qE 'UAo4BtYi|MCP [Pp]roxy' README.md context/development.md && grep -qF 'claude mcp add --transport sse tidewave http://localhost:4000/tidewave/mcp' README.md && grep -qF 'claude mcp add --transport sse tidewave http://localhost:4000/tidewave/mcp' context/development.md
```
