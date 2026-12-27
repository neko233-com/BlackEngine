# 参与 BlackEngine 开发

向 [neko233-com/BlackEngine](https://github.com/neko233-com/BlackEngine) 的 `main` 提交 Pull Request。第一次贡献可以从可复现的缺陷、单个编辑器交互或缺失的测试开始。修改公开接口、存档格式或平台支持范围前，建议先在 Issue 里说明使用场景和兼容方案。

## 准备环境

在仓库根目录使用 PowerShell 7.7+。源码使用 Wang，工具入口用 Wang 或 PowerShell。Wang 编译器和运行时在同级 `wang` 仓库构建。解析器只接受明确指定的有效 Release 或同级仓库的 Release，编辑器还会核验固定的发行版本。不要复制编译器或修改依赖缓存。

使用官方 HTTPS origin 的 main 工作区先运行一次下方命令。它会核验远端、尝试快进并选择增量测试。用个人 fork 提交 PR 时保留自己的远端，直接从下一节的显式检查开始。同步遇到本地修改或分叉时，保留工作区并先查看报错。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 dev
```

## 组织改动

- 一个 PR 解决一个可描述的问题。标题写出模块和用户可观察的变化，例如「Editor：修复切换 CDN 站点后仍可复用旧上传计划」。不要混入无关格式化、依赖升级或生成目录。
- 引擎实现放在 `src/`、`editor/`、`packages/`。遵守[仓库规则](AGENTS.md)和[编辑器规则](editor/AGENTS.md)。引擎通用行为与业务定制分开，第三方云适配器、账号和服务地址不要硬编码进运行时。
- 物理使用固定 tick。相同初态和输入必须可重放。编辑器保留稳定 ID、源局部变换和项目身份。打开工程不得运行工程代码。显式构建、部署与扩展执行必须能看清目标和副作用。
- 改动公开签名时同步更新[接口约定](docs/interface-lock.md)。修改配置、网络或存档格式时，写明旧数据能否读取、迁移与回退方法。面向玩家的新 UI 覆盖简体中文、繁体中文和英文。
- 缺陷修复附最小复现和回归用例。新功能覆盖正常路径与至少一个关键失败场景。测试使用可丢弃的项目、临时密钥和本机服务。不要提交访问令牌、私钥、未脱敏日志、真实业务资源、编译产物或测试探针到玩家包。

## 选择验证

只跑受影响的检查。先执行无界面用例。表中命令是示例，请换成本次相关的模块和选择器。

| 改动 | 建议验证 |
| --- | --- |
| 引擎模块 | `pwsh -NoProfile -File ./tools/be.ps1 impact src/core/ObjectPool.wang`，再运行 `pwsh -NoProfile -File ./tools/be.ps1 test object_pool` |
| 编辑器逻辑 | `pwsh -NoProfile -File ./tools/be.ps1 unit cdn_server toolbar` |
| 可见交互 | 运行对应窗口的输入回放。构建与 CDN 内置窗口用 `pwsh -NoProfile -File ./editor/tests/build-window.ps1`。保留 1920×1080 PNG，PR 中附关键画面 |
| CDN 上传、投递、适配器或相关协议 | `pwsh -NoProfile -File ./tools/test-kiri-cdn.ps1`。相同输入复用成功回执，纯界面或文档调整无需重跑容器 |
| 桌面热更 | `pwsh -NoProfile -File ./tools/test-kiri-updates.ps1`。单平台修改用 `-Platform windows` 或 `-Platform linux` |
| 桌面包内容 | `pwsh -NoProfile -File ./tools/test-desktop-distribution.ps1` 检查文件清单。需要原生包验证时单列主机与产物 |

`impact` 只分析引擎 Wang 依赖。脚本、配置和编辑器需要单独选例。详见[增量验证](docs/fast-dev.md)和 [Kiri 验证](docs/kiri.md)。请分别记录解释器、原生后端、容器、GPU 和真机的实际覆盖。缓存命中写明 key，受阻项给出报错和未验证范围。

## 提交与评审

1. 检查 `git status --short`、`git diff --check`、`git diff` 和 `git diff --cached`。逐个核对新增文件及锁文件，尤其注意共享工作区里其他人的修改。
2. 按 [PR 模板](.github/pull_request_template.md) 写明原行为、修改后行为、复现步骤和验证结果。可关联 Issue。仍在验证或等待接口决策时先标为草稿。
3. 评审者重点核对边界、兼容性、失败后的状态、性能以及测试是否能重现问题。收到反馈后标明修改位置和复测结果，保留未解决的讨论。
4. 合并与发布分开处理。涉及发行的变更补充 CHANGELOG 和产物核验说明。Windows x64 的 ZIP、MSI 与 Apple Silicon 的 macOS arm64 ZIP 分别由对应原生主机生成。普通 PR 无需上传发行包或操作生产 CDN。
