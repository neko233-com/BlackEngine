---
name: blackengine-testing
description: BlackEngine 测试与验收：wang check、@Test 单元（VM 与 --native 双跑）、templates.ps1 Check/Replay/Test、be test/dev/impact、tools/test-*.ps1 定向回归、构建与安装读回、证据记录与未验证项声明。用于验证改动、补回归测试、写验收报告。
license: MIT
metadata:
  author: neko233-com
  version: "0.1.0"
---

# BlackEngine 测试与验收

**Related skills:** `blackengine-debugging`、`blackengine-code-review`、`blackengine-optimization`。

验收格式：先给一行结果，再给范围、命令、数字/哈希、耗时；失败给退出码与相关输出尾部。**未跑 / 未验证的项必须明说，不能勾选为通过。**

## 1. 分层选择（只做与改动相关的检查，再按需完整验收）

| 层级 | 命令 | 适用 |
| --- | --- | --- |
| 编译/静态检查 | `wang check <file>` | 任何源码改动先过 |
| 单元测试 | `wang test tests/<Name>.test.wang -j 2` | 改动模块的 `@Test` |
| Native 对照 | 同上加 `--native` | 行为、所有权、确定性改动必跑 |
| 定向脚本 | `pwsh -NoProfile -File tools/test-<area>.ps1` | 子系统契约、CLI、清单、平台边界 |
| 模板工程 | `pwsh -NoProfile -File tools/templates.ps1 -Action Check|Test -Project <p>` | 模板、`src/`、关卡 |
| 离线回放 | `pwsh -NoProfile -File tools/templates.ps1 -Action Replay -Project <p>` | 确定性画面与帧哈希 |
| 构建/安装读回 | `pwsh -NoProfile -File tools/player.ps1 <target> -Project <p> [-VerifyInstall]` | 发布面改动 |
| 视觉/像素验收 | `tools/canvas-*.ps1`、`tools/windows/*`、`web/verify-*.mjs` | UI/渲染/GPU |
| 引擎自检/影响 | `be status`、`be doctor --context`、`be dev`、`be impact`、`be test <selector>` | 开工与快速定位 |

`be test` 支持 `auto`、`name[:function]` 子串选择与显式测试文件路径；完整用法见 `tools/be.ps1` 头部注释与 `docs/fast-dev.md`。

## 2. 开发循环

```powershell
pwsh -NoProfile -File ./tools/be.ps1 dev          # 同步主仓 + 选受影响测试（不清理本地修改）
pwsh -NoProfile -File ./tools/be.ps1 test <selector>
pwsh -NoProfile -File ./tools/be.ps1 build        # 根 native AOT（走内容缓存）
```

- 开工先 `dev`，局部改动优先 `be test 模块:函数子串` / `wang test <file> -j N`；只改文档/脚本不需要全量引擎测试。
- 修复 bug：先写能复现的失败用例，再改代码，再跑相邻回归。
- 测试使用受管临时目录（`build/` 或 `New-BeRunCache`），不污染用户工程与真实系统目录。
- 需要外部工具/网络的测试单列（是否有 Git、Node、Emscripten、MuMu、Edge、真机）。

## 3. 证据与报告

- 记录实际执行的命令、退出码、关键 JSON 字段、数字、哈希、环境（宿主/后端/分辨率/编译器 SHA-256）。
- 区分：VM / native / WBC / 构建产物 / 模拟宿主 / 真机 / 实体输入。
- 合成输入向量数 ≠ 装机次数；源码导出 ≠ 实机运行；软件光栅 ≠ GPU 实测。
- 回归脚本与文档记录同步：新增能力写清验证命令与限制，未验证项留在 `[ ]`。
- 共享接口改动同步 `docs/interface-lock.md`。

## 4. 测试代码规则

- 仅 Wang（`*.test.wang`），文件与用例名 PascalCase，使用 `@Test`、`Assert`、`AssertEq`、`Panic`。
- 确定性测试：同一输入两次运行结果一致（含 `FrameHash` 类校验）；不读墙钟/随机/网络。
- 不吞失败、不跳过：`--native` 失败必须当作失败修；不支持的文件显式列出。
- 临时工程用唯一目录并在 `finally` 清理；不覆盖用户正在用的兄弟目录（如 `../vbuilder`）。

## 5. 常用定向回归（按改动领域选）

```powershell
pwsh -NoProfile -File tools/test-templates.ps1
pwsh -NoProfile -File tools/test-wang-resolver.ps1
pwsh -NoProfile -File tools/test-platform-modules.ps1
pwsh -NoProfile -File tools/test-agent.ps1
pwsh -NoProfile -File tools/test-desktop-distribution.ps1
pwsh -NoProfile -File scripts/test-build-cache.ps1
```

完整脚本列表见 `tools/test-*.ps1`、`scripts/test-*.ps1`、`tools/windows/`、`tools/android/`、`web/`。

## 6. 反模式

- “编译过了就算完成”——没有运行目标路径。
- 用 mock/单元测试替代目标平台安装或像素读回。
- 改测试期望值去迁就错误实现。
- 不写未验证项，或用另一平台的结果替代。
