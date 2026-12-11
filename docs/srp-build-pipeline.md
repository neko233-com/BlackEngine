# SRP-style 构建流水线（`src/tools/srp.wang`）

对标 Unity SRP / 可编程 build pipeline：用户声明步骤（id / kind / enabled / deps / params），
引擎负责依赖排序、循环检测、处理器派发、报告与确定性文本。纯 Wang，公开 API PascalCase。

## 边界（先读这段）

- **本车道只做纯 Wang 流程编排。** 步骤处理器在内存里记录/估算产物，不做真实文件复制、
  不调用压缩 codec、不调用签名或平台 SDK。
- `[planned]`：真实压缩、真实签名、web/wasm 打包、平台 SDK 调用尚未接线。
- `[blocked]`：Android APK/NDK、iOS Xcode codesign 在本机/本车道缺工具链，显式报错，不静默降级。
- 无全局可变状态：顶层只有不可变字符串字面量；所有状态经参数/返回值传递（AOT 安全）。
- 无墙钟、无随机源。字节数来自 `(name, platform)` 的 SHA256 派生hash + 固定系数，不是真实文件大小。
- 只读参考：`src/tools/distribution.wang`、`tools/be.ps1`、`scripts/pack.ps1` 未修改；
  未接入 `main.wang` / CLI；未改 `docs/interface-lock.md`（本车道只新增 API，不改既有签名）。

## 数据流

```
BuildStep{id, kind, enabled, deps:List<string>, params:Map<string,string>}
        └─ SrpStepAdd → SrpPipeline{steps}
BuildContext{input, output, platform, features, dry_run}
        ├─ SrpOrder(pipeline, out_order, out_error) -> bool   // 拓扑序 + 循环/未知依赖检测
        └─ SrpExecute(pipeline, ctx) -> BuildReport
                 ├─ step_results: List<StepResult>            // ok | skipped | failed + 前后字节
                 ├─ artifacts: List<Artifact>                // name / bytes / producer / note
                 ├─ bytes_in / bytes_out
                 ├─ errors: List<string>                     // 失败必带原因，不静默
                 └─ wrote / output_file                      // dry-run 恒 false / ""
SrpFromText(text) -> SrpScript{context, pipeline}
SrpToText(script) -> string                                  // 固定键序，往返同字节
SrpReportText(report) / SrpManifestText(report) -> string    // 确定性序列化
```

## 公开 API（签名即事实）

| 函数 | 返回 | 说明 |
|---|---|---|
| `SrpParamsNew()` | `Map<string,string>` | 新建显式参数 Map |
| `SrpParamSet(params, key, value)` | `void` | 写参数（覆盖） |
| `SrpStepNew(id, kind, enabled, deps, params)` | `BuildStep` | 声明步骤 |
| `SrpStepParam(step, key, value)` | `void` | 步骤内写参数 |
| `SrpDepsNew(csv)` | `List<string>` | 逗号列表 → 依赖列表 |
| `SrpPipelineNew()` | `SrpPipeline` | 新建流水线 |
| `SrpStepAdd(pipeline, step)` | `bool` | 追加；重复 id 返回 false |
| `SrpFindStepIndex(pipeline, id)` | `int64` | 查下标，未找到 -1 |
| `SrpContextNew(input, output, platform, features_csv, dry_run)` | `BuildContext` | 构建上下文 |
| `SrpContextFeature(ctx, feature)` | `void` | 追加 feature flag（去重） |
| `SrpKinds()` | `List<string>` | 支持的 kind 列表 |
| `SrpCapability(platform)` | `PlatformCapability` | 显式平台能力矩阵 |
| `SrpOrder(pipeline, out_order, out_error)` | `bool` | Kahn 稳定拓扑序；失败写 `out_error` |
| `SrpExecute(pipeline, ctx)` | `BuildReport` | 执行；dry-run 不落盘 |
| `SrpReportText(report)` | `string` | 报告定序文本 |
| `SrpManifestText(report)` | `string` | 落盘清单定序文本 |
| `SrpIntText(v)` | `string` | 确定性 int64 → text |
| `SrpSplitCsv(text)` / `SrpJoinCsv(xs)` | `List<string>` / `string` | 逗号列表互转 |
| `SrpFromText(text)` | `SrpScript` | 解析构建脚本子集 |
| `SrpToText(script)` | `string` | 规范化输出构建脚本 |

## 步骤图

- `deps` 是步骤 id 列表。执行顺序由 `SrpOrder` 计算，与声明顺序无关；同层保持声明顺序。
- 未知依赖、重复 id、环：返回 `false` + 明确错误文本；`SrpExecute` 直接产出 `ok=false` 的报告，
  不跑任何步骤，不写盘。
- `enabled=false` 的步骤产出 `status="skipped"` 的 `StepResult`，不执行处理器；其依赖边仍满足排序，
  不连带跳过下游（Unity 风格：禁用步骤不阻断图）。

## 处理器（`kind` + if 链，无函数指针）

| kind | 必需 params | 可选 params | 行为（全部内存态） |
|---|---|---|---|
| `copy` | `src` | `dst` | 新增产物；`dst` 缺省取 `src` 的文件名。不读源文件 `[planned]` |
| `compress` | — | — | 所有产物字节 ×3/4，标注 `[planned]`；无真实 codec `[planned]` |
| `strip` | — | — | 所有产物字节 ×9/10，标注 `[planned]`；无真实符号表处理 `[planned]` |
| `prune` | `match` | — | 删除名字含 `match` 的产物 |
| `rename` | `from`,`to` | — | 改名首个精确匹配产物；找不到即失败 |
| `manifest` | — | `name` | 生成清单文本产物，缺省名 `build.srp-manifest.txt` |
| `sign` | — | `name` | dry-run：记录 `signature.srp` 标记；live：因能力不足显式失败 `[planned]/[blocked]` |
| `dryrun` | — | — | 只记录 "0 disk write(s)" 标记 |

未知 kind、缺失必需 param、无产物可压缩/裁剪、改名未命中 → `status="failed"` + 报告 `errors`，
执行立即停止，失败不静默。

## 平台 capability（显式矩阵，不是自动探测）

| platform | known | can_package | 纯处理步骤 | can_sign | 说明 |
|---|---|---|---|---|---|
| `windows` | true | true | 全部可用 | false | x64 native package 可落清单；真实 Authenticode `[planned]` |
| `linux` | true | true | 全部可用 | false | x64 native package 可落清单；真实签名 `[planned]` |
| `android` | true | false | 全部可用 | false | `[blocked]` 需 Android SDK + NDK，本车道未接线 |
| `ios` | true | false | 全部可用 | false | `[blocked]` 需 Xcode/codesign，本车道未接线 |
| `web` | true | false | 全部可用 | false | `[planned]` wasm bundle 打包未接线 |
| 其它 | false | false | 全部不可用 | false | 直接报 `unsupported platform` |

`dry_run=true` 时 capability 不拦截（不触碰 SDK/磁盘）；live 且 `can_package=false` 时
`SrpExecute` 置 `ok=false` 并写入 `cannot materialize artifacts` + 平台说明。

## 构建脚本文本子集

`SrpFromText` / `SrpToText` 用 `key: value` + `[section]` + 逗号列表：

```
[context]
input: assets/input.bin
output: dist/out
platform: windows
features: shadows,editor
dry_run: true

[step]
id: copy_game
kind: copy
enabled: true
deps:
params: dst=game.exe,src=assets/game.exe

[step]
id: compress_game
kind: compress
enabled: true
deps: copy_game
params:
```

- `#` 起整行注释；空行忽略；未知键忽略。
- `params` 是 `k=v,k=v` 逗号列表；`SrpToText` 按 key 排序，保证 Map 顺序不扰动字节。
- 文本子集限制：值中不得含 `,` 或 `=`；不支持转义/引号/嵌套。需要复杂字符串时用 API 构造。
- 规范化：`SrpToText(SrpFromText(text))` 产生规范文本；对规范文本再做一次往返同字节（有测试佐证）。

## 确定性 / 落盘规则

- 同一 `BuildContext` + `SrpPipeline` 双跑：`SrpReportText` 与 `SrpManifestText` 同字节
  （测试 `same_context_twice_yields_identical_report_bytes`）。
- `dry_run=true`：不调用任何 `fs.*` 写函数；`wrote=false`、`output_file=""`，测试用 `fs.exists` 断言文件不存在。
- live 且平台 `can_package=true`：只写一个 `build.srp-manifest.txt`（固定键序）。没有真实产物复制、
  压缩落地或签名文件。
- 字节统计：`bytes_in` 是输入桩的确定性估算；`bytes_out` 是结束时全部产物字节和；
  `StepResult.bytes_before/after` 记录每步变化。

## 验证（本车道，未跑全量）

新编译器：`C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe`

```
wang check src\tools\srp.wang
  ok: 2 module(s), 93 function(s), 10 struct(s)

wang test tests\srp.test.wang
  result: 10 passed, 0 skipped, 0 failed, 10 total

wang test tests\srp.test.wang --native
  native: 10 passed, 0 failed, 0 unsupported, 1 file(s)
```

覆盖：解析往返、依赖顺序、循环/未知依赖拒绝、禁用步骤跳过、dry-run 不落盘、
失败不静默、双跑报告字节一致、平台 capability、全处理器 if 链、live 清单落盘 + sign 阻塞。
未跑 `be test` 全量（整合者负责）。

## 接线状态

- `[implemented]` 流程编排 / 排序 / 循环检测 / 报告 / 文本 / dry-run / 平台矩阵。
- `[planned]` 真实压缩 codec、真实签名、web wasm 打包、平台 SDK 调用。
- `[blocked]` Android NDK / iOS Xcode 工具链（本机缺失/本车道不接线）。
- 未接入 `tools/be.ps1` / `scripts/pack.ps1` / `src/main.wang`；本车道未做 git 写操作。