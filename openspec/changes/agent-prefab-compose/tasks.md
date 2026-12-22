## 1. 实现
- [x] 注册带 schema 的 editor.prefab.compose，支持 dryRun 和稳定映射
- [x] 接入整组撤销、重做、选择和保存
## 2. 验收
- [x] 验证局部位置、非法输入原子性、重做和 CLI 复用
- [x] 校验文档、示例、VM、native 与 OpenSpec
- [ ] 在 Windows 和 Linux 宿主复验
- [x] 严格检查原生 AgentCli，验证离线 Full 的多物体批次和独立进程。VM 和原生的 Prefab 15 项均通过，包含同大小网格修改、YAML 重建、两份实例的旋转隔离和释放引用。
