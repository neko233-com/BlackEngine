## 1. 实现
- [x] 注册带 schema 的 editor.prefab.compose，支持 dryRun 和稳定映射
- [x] 接入整组撤销、重做、选择和保存
## 2. 验收
- [x] 验证局部位置、非法输入原子性、重做和 CLI 复用
- [x] 校验文档、示例、VM、native 与 OpenSpec
- [ ] 在 Windows 和 Linux 宿主复验
  - 2026-12-23 Linux x86_64 原生宿主已实测（Ubuntu 22.04，Wang Release `099eb084...`）：`src/AgentCli.wang --ownership` 通过（63 modules / 1747 functions / 211 structs，0 错误）；`tests/EditorTools.test.wang` Prefab 过滤 5 项 VM `5 passed, 0 failed`、native `5 passed, 0 failed`（native 二进制落盘后实跑）。
  - Windows 宿主本轮实测 `[blocked]`：`POKO-WINDOWS-DE` 仅有 pwsh 7.6.11（仓要求 ≥7.7）、无 MSVC `cl.exe`/`link.exe` 或 MinGW gcc，`wang` 无 release 二进制；未改动其本地旧分支 checkout。故本条双宿主条件未全部满足，保持未勾选。
- [x] 严格检查原生 AgentCli，验证离线 Full 的多物体批次和独立进程。VM 和原生的 Prefab 15 项均通过，包含同大小网格修改、YAML 重建、两份实例的旋转隔离和释放引用。
- [x] 同会话 ID 变化时拒绝过期的 `expectFirstId`。EditorTools 的 Prefab 用例在 Wang VM 和 native 各通过 3 项，AgentCli 严格所有权检查通过 63 个模块。通过 `be agent batch` 和原生 AgentCli 复验预览 4、冲突后下一 ID 为 5、重试放置 5 和 6、整组撤销。
- [x] 修复最后一个可分配 ID 被提前拒绝。EditorTools 的 Prefab 用例在 Wang VM 和 native 各通过 4 项。`be agent batch` 复验预览和放置 9007199254740990、9007199254740991，拒绝下一组，保存并重新加载后仍可按原 ID 读取。
- [x] 保存失败返回每步工具错误。VM 和 native 定向回归及 5 项场景序列化用例各通过。原生 Agent 批次复验失败后仍有 6 个实体，保存到新路径后可撤销并再按 ID 重载。
- [x] 读取失败返回每步工具错误。Wang Release `D8DD0DF14D20` 的 Prefab 与场景格式用例在 VM、native 各通过 6 项与 5 项。原生 Agent 批次依次拒绝目录和缺失文件，保留编号 4 的选择与整组撤销，之后可读回 YAML。
- [x] 内容错误同样返回工具错误。源码和原生 Agent CLI 的同一批次逐字一致，拒绝 8 个异常文件，含截断记录、残缺向量、不完整指数、整数溢出、引号不闭合、格式错配、普通文本和仅有元数据的 YAML。保留选中实体 4，撤销后仍可加载实体 19。VM/native 对场景格式与 Prefab 各通过 32 项，有限科学计数和带符号小数仍可读取。
- [x] 场景文件存取拒绝负数和重复数字 ID。VM/native 编辑器格式各通过 12 项。源码和原生 Agent CLI 都能载入 4096 个相邻大整数 ID，再拒绝末尾重复及负数 ID。两边保存的 YAML 逐字节一致，重载仍有 4096 个实体。另验小场景原选择、撤销和回读，以及错误时保留原文件和待保存标记。
- [x] 汉字 Prefab 与物件名称可预览、放置、保存和回读。源码和原生 Agent 的场景文本及 YAML 保存逐字节一致，原名和 ID 均保留。VM/native 各通过 8 项 Prefab 用例。
