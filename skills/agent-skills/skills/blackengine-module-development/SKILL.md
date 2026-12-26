---
name: blackengine-module-development
description: 开发并集成 BlackEngine 官方模块/包/独立仓库：仓库结构（README/README-CN、LICENSE、wang.toml、src、tests、tools、tags.csv）、模块元数据、纯 Wang CLI + pwsh 薄入口、测试双端、跨平台构建、BlackEngine 集成点（packages/、可选包、platforms/、sdk-repos.json、plugin-tags、桌面发行清单与 interface-lock）。用于新增官方库、模块或技能模块。
license: MIT
metadata:
  author: neko233-com
  version: "0.1.0"
---

# BlackEngine 模块开发

**Related skills:** `blackengine-wang-patterns`、`blackengine-testing`、`blackengine-platform-export`、`blackengine-code-review`。

BlackEngine 生态的“模块”可以是：

1. **引擎内目录**：`src/<domain>/`（核心能力）、`platforms/<id>/`（平台模块）。
2. **vendored 官方库**：`packages/<name>/`（纯 Wang，保留上游 `README`、`wang.toml`、`tests/`）。
3. **独立兄弟仓库**：`BlackEngine-<Name>` / 官方包仓库，同级目录 checkout；引擎按需接入，不复制子模块。

## 1. 独立仓库模板

```text
BlackEngine-<Name>/
├── README.md / README-CN.md   双语，写清能力、边界、API、命令、实测证据
├── LICENSE
├── wang.toml                  [package] name/version/entry + [dependencies]
├── src/                       Lib.wang 入口 + 实现；resources/ 默认配置
├── tests/                     *.test.wang（@Test），夹具放 tests/resources/
├── tools/                     可选：薄 pwsh 入口 + 验证脚本
└── tags.csv                   Inspector/插件标签（如需）
```

- 包名小写（`blackengine-inventory` 等）；公共 API PascalCase；确定性、无墙钟/无隐式全局（见 `blackengine-wang-patterns`）。
- JSON 配置 + 校验、事件队列、有界容量、事务回滚是官方库的常见契约。
- 第三方来源保留 LICENSE 与 NOTICE；禁止把无关大文件或密钥放进仓库。

## 2. 纯 Wang CLI + pwsh 薄入口

- 计算、解析与文件操作写在 `src/*.wang`；`tools/<name>.ps1` 只做参数转交、定位编译器/依赖与 `Invoke-BeProcess`。
- 统一单行 JSON：`schema`、`ok`、`action`、错误码/原因、耗时；失败非零退出。
- 参数解析、越界、链接/路径逃逸、重复键等拒绝路径都要有测试。
- 如 CLI 需要被多 Agent 复用，参考 `BlackEngine-agent-skills` 的 `tools/skills.ps1`（薄入口）+ `src/*.wang`（核心）。

## 3. 接入 BlackEngine

| 接入类型 | 要改的位置 |
| --- | --- |
| 引擎源码能力 | `src/<domain>/`、`tests/<Name>.test.wang`、`docs/<name>.md`、必要时 `docs/interface-lock.md` |
| 可选包 | `packages/<name>/`（`wang.toml`、`src/`、`tests/`、`README*`），并登记到 `src/tools/OptionalPackages.wang` / `docs/optional-packages.md` 与 `README.md` |
| 平台模块 | `platforms/<id>/module.json` + `SKILL.md`（frontmatter `name` 与目录一致）、`PlatformModules.wang` 路径表、相关导出/测试 |
| SDK 仓库 | `tools/sdk-repos.json`、`src/tools/SdkMacros.wang`、`docs/sdk-macros.md`、`tools/sdk-macros.ps1` |
| 插件/工具标签 | `tools/plugin-tags.csv` / `tools/plugin-tags.ps1`、说明文档 |
| 桌面发行 | `scripts/desktop-distribution.ps1` 的 `Get-BeDesktopInputs`（或 Full/Windows 追加清单）、`tools/windows-authoring.txt`；跑 `tools/test-desktop-distribution.ps1` |
| 默认技能/Agent | 由 `BlackEngine-agent-skills` 模块统一提供，不要在引擎里复制第二份（仅保留运行期必需的 `platforms/*/SKILL.md` 镜像并保持同步） |

- 桌面发行严格校验树内容：新增文件必须进入清单，否则 `Assert-BeDesktopTree` 失败。
- 模板相关改动同步 `templates/sources/<id>.sha256` 与 `catalog.json` 的 pin；不要手改生成物。
- 共享接口/行为变化同步 `docs/interface-lock.md` 与对应文档。

## 4. 验证基线

```powershell
# 包/模块内
wang check src/Lib.wang
wang test tests -j 2
wang test tests -j 2 --native
# BlackEngine 集成回归（按接入面选择）
pwsh -NoProfile -File tools/test-desktop-distribution.ps1
pwsh -NoProfile -File tools/test-windows-release.ps1
pwsh -NoProfile -File tools/test-platform-modules.ps1
pwsh -NoProfile -File tools/test-package-graph.ps1
```

- 跨平台结论分别记录（Windows / macOS / Linux 原生构建与运行）；交叉编译产物不能冒充目标机实跑。
- 独立仓库的 README 写清实测环境、命令、结果与未验证项。

## 5. 常见坑

| 坑 | 修正 |
| --- | --- |
| 新文件忘了加桌面发行清单 | `test-desktop-distribution.ps1` 报 `Unexpected desktop file`，补清单并重跑 |
| 平台技能 `name` 与目录不一致 | Agent Skills 规范要求 `name` 与父目录同名 |
| 把库代码复制进引擎而不是 vendoring | 用 `packages/` 或独立仓依赖，保留上游来源与锁 |
| 在模块里引入第二套时钟/随机 | 由调用方传入 tick 与种子 |
| 只跑 VM 测试 | 必跑 `--native` |
