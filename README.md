# Eutopia extensions

The capability layer of Eutopia: the seven components a complete agent has. This layer is
necessary rather than optional — what is genuinely optional is supplied by the ecosystem as
a plugin, published by whoever wrote it and installed by whoever wants it, and never
shipped with the harness.

| Component | Responsibility |
|:--|:--|
| `eutopia-ptc` | Programmatic tool calling: tools invoked from code |
| `eutopia-workflow` | A multi-step workflow a task can run |
| `eutopia-mcp` | MCP clients, servers and resources |
| `eutopia-command` | Named commands a session can invoke |
| `eutopia-telemetry` | Traces and metrics for a running instance |
| `eutopia-lsp` | A language server, offered to the model as a tool |
| `eutopia-schedule` | Work that starts at a time rather than on request |

Each has its own contract in [`docs/reference/`](docs/reference/), in English and Chinese,
with a record that keeps the two sides in step.

## Chinese

Eutopia 的扩展：完整智能体所具备的七个组件，即能力层。这一层是必要的，而非可选——
真正可选的东西由生态以插件形式提供，由写它的人发布、由想要它的人安装，**绝不随 harness 一起发布**。

| 组件 | 职责 |
|:--|:--|
| `eutopia-ptc` | 程序化工具调用：用代码调用工具 |
| `eutopia-workflow` | 任务可以运行的多步工作流 |
| `eutopia-mcp` | MCP 客户端、服务器与资源 |
| `eutopia-command` | 会话可以调用的命名命令 |
| `eutopia-telemetry` | 运行中实例的追踪与指标 |
| `eutopia-lsp` | 语言服务器，作为工具提供给模型 |
| `eutopia-schedule` | 在某个时刻而非被请求时开始的工作 |

每个组件在 [`docs/reference/`](docs/reference/) 有中英双语契约，并有记录文件保持两侧同步。
