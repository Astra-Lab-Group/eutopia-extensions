# Eutopia extensions

The capability layer of Eutopia: the seven components a complete agent has. This layer is
necessary rather than optional — what is genuinely optional is supplied by the ecosystem
as a plugin, published by whoever wrote it and installed by whoever wants it, and never
shipped with the harness.

Each component has its own contract in [Reference](reference/), in English and Chinese,
with a record that keeps the two sides in step.

## The seven components

| Component | Responsibility |
|:--|:--|
| [`eutopia-ptc`](reference/ptc.md) | Programmatic tool calling: tools invoked from code |
| [`eutopia-workflow`](reference/workflow.md) | A multi-step workflow a task can run |
| [`eutopia-mcp`](reference/mcp.md) | MCP clients, servers and resources |
| [`eutopia-command`](reference/command.md) | Named commands a session can invoke |
| [`eutopia-telemetry`](reference/telemetry.md) | Traces and metrics for a running instance |
| [`eutopia-lsp`](reference/lsp.md) | A language server, offered to the model as a tool |
| [`eutopia-schedule`](reference/schedule.md) | Work that starts at a time rather than on request |
