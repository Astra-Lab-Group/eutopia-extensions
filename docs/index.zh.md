# Eutopia 扩展

Eutopia 的能力层：完整智能体所具备的七个组件。这一层是必要的，而非可选——
真正可选的东西由生态以插件形式提供，由写它的人发布、由想要它的人安装，**绝不随 harness 一起发布**。

每个组件在[参考](reference/)有中英双语契约，并有记录文件保持两侧同步。

## 七个组件

| 组件 | 职责 |
|:--|:--|
| [`eutopia-ptc`](reference/ptc.md) | 程序化工具调用：用代码调用工具 |
| [`eutopia-workflow`](reference/workflow.md) | 任务可以运行的多步工作流 |
| [`eutopia-mcp`](reference/mcp.md) | MCP 客户端、服务器与资源 |
| [`eutopia-command`](reference/command.md) | 会话可以调用的命名命令 |
| [`eutopia-telemetry`](reference/telemetry.md) | 运行中实例的追踪与指标 |
| [`eutopia-lsp`](reference/lsp.md) | 语言服务器，作为工具提供给模型 |
| [`eutopia-schedule`](reference/schedule.md) | 在某个时刻而非被请求时开始的工作 |
