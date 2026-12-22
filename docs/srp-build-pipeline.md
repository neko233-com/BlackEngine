# SRP-style 构建流水线（`src/tools/Srp.wang`）

对标 Unity SRP / 可编程 build pipeline：用户声明步骤（id / kind / enabled / deps / params），
引擎负责依赖排序、循环检测、处理器派发、报告与确定性文本。纯 Wang，公开 API PascalCase。

## 边界（先读这段）

- **纯 Wang 流程编排。** live：`copy` 真实读/写文件，`compress` 真实 raw LZ4 封装；
  `strip` 显式 `[blocked]` 拒绝。
- `[planned]`：真实签名、web/wasm 打包、平台 SDK 调用尚未接线。
- `[blocked]`：strip（当前缺少 PE/ELF 符号/调试信息写入器）、Android APK/NDK、
  iOS Xcode codesign；显式报错，不静默降级、不做假比例收缩。
- 无全局可变状态：顶层只有不可变字面量；所有状态经参数/返回值传递（AOT 安全）。
- 无墙钟、无随机源。live 字节数 = 真实文件长度 / 封装长度；dry-run 用确定性内存估算，不触碰磁盘。
- 此处的 `strip` 指 PE/ELF 符号剥离。工程的 [Player 模块裁切](player-modules.md) 根据模块依赖图选择玩法源码，独立于该处理器。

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
| `SrpLz4Wrap(raw)` | `bytes` | 打包为 `BE-LZ4-1` 封装头 + raw LZ4 块 |
| `SrpLz4Unwrap(env)` | `SrpLz4Result` | 校验封装头并解压回原文；`ok / bytes / error_at / orig_len / packed_len` |
| `SrpFromText(text)` | `SrpScript` | 解析构建脚本子集 |
| `SrpToText(script)` | `string` | 规范化输出构建脚本 |

## 步骤图

- `deps` 是步骤 id 列表。执行顺序由 `SrpOrder` 计算，与声明顺序无关；同层保持声明顺序。
- 未知依赖、重复 id、环：返回 `false` + 明确错误文本；`SrpExecute` 直接产出 `ok=false` 的报告，
  不跑任何步骤，不写盘。
- `enabled=false` 的步骤产出 `status="skipped"` 的 `StepResult`，不执行处理器；其依赖边仍满足排序，
  不连带跳过下游（Unity 风格：禁用步骤不阻断图）。

## 处理器（`kind` + if 链，无函数指针）

| kind | 必需 params | 可选 params | 行为 |
|---|---|---|---|
| `copy` | `src` | `dst` | live：读真实源文件字节并写到输出目录；源缺失/为空/目录/非法路径显式 `failed`；dry-run 只做确定性估算，不读不写。`dst` 缺省取 `src` 文件名 |
| `compress` | — | — | live：产物 payload 用 wang-lz4 真实 raw LZ4 压缩，包 `BE-LZ4-1` 封装头（魔数 + 原始长度 + 压缩长度 + LZ4 块，固定十进制），产物 bytes = 封装长度；无产物/无 payload 显式失败；dry-run 估算 |
| `strip` | — | — | `[blocked]`：本车道无 PE/ELF 符号/调试剥离写入器，live/dry-run 均显式失败，不做假比例收缩 |
| `prune` | `match` | — | 删除名字含 `match` 的产物 |
| `rename` | `from`,`to` | — | 改名首个精确匹配产物；找不到即失败 |
| `manifest` | — | `name` | 生成清单文本产物，缺省名 `build.srp-manifest.txt`；名称经词法校验 |
| `sign` | — | `name` | dry-run：记录 `signature.srp` 标记；live：因能力不足显式失败 `[planned]/[blocked]` |
| `dryrun` | — | — | 只记录 "0 disk write(s)" 标记 |

### `BE-LZ4-1` 封装格式

```
"BE-LZ4-1\n" + <origLen 十进制> + "\n" + <packedLen 十进制> + "\n" + <raw LZ4 block>
```

- 载荷经 wang-lz4 压缩/解压；`origLen` 作为解码器上限校验，解压后长度必须等于 `origLen`。
- 封装头为 ASCII 文本、固定字段顺序，无墙钟、无随机；`SrpLz4Unwrap` 校验魔数/长度/载荷并回原文。

未知 kind、缺失必需 param、无产物可压缩/裁剪、改名未命中 → `status="failed"` + 报告 `errors`，
执行立即停止，失败不静默。

## 平台 capability（显式矩阵，不是自动探测）

| platform | known | can_package | 纯处理步骤 | can_sign | 说明 |
|---|---|---|---|---|---|
| `windows` | true | true | copy/compress/prune/rename/manifest；strip `[blocked]` | false | x64 native package 可落盘；真实 Authenticode `[planned]`；PE 符号/调试剥离 `[blocked]` |
| `linux` | true | true | copy/compress/prune/rename/manifest；strip `[blocked]` | false | x64 native package 可落盘；签名 `[planned]`；ELF 符号/调试剥离 `[blocked]` |
| `android` | true | false | 同上（strip `[blocked]`） | false | `[blocked]` 需 Android SDK + NDK，当前未接线 |
| `ios` | true | false | 同上（strip `[blocked]`） | false | `[blocked]` 需 Xcode/codesign，本车道未接线 |
| `web` | true | false | 同上（strip `[blocked]`） | false | `[planned]` wasm bundle 打包未接线 |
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
  （测试 `SameContextTwiceYieldsIdenticalReportBytes`、`RepeatedLiveRunYieldsIdenticalReportBytes`）。
  报告/清单不写墙钟、不写随机值；live 路径来自 ctx 与步骤参数，重复执行稳定。
- `dry_run=true`：不读不写磁盘；`wrote=false`、`output_file=""`，测试用 `fs.exists` 断言文件不存在。
- live 且平台 `can_package=true`：所有产物落 `ctx.output`——压缩产物写 `BE-LZ4-1` 封装字节，
  未压缩产物写原始 payload；随后写 `build.srp-manifest.txt`（固定键序）。产物名/源路径经词法
  校验，拒绝 `..`、绝对路径与非法文件名；目录按需创建。
- 字节统计：`bytes_in` 是输入桩的确定性估算；`bytes_out` 是结束时全部产物字节和；
  `StepResult.bytes_before/after` 记录每步变化。

## 增量复验与历史结果

在仓库根目录运行。`Get-Wang` 默认从兄弟仓库的 `target/release` 选择宿主机 Release 编译器。只运行本模块和直接关联的落盘测试。

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
Invoke-BeProcess $w @('check','src/tools/Srp.wang') 90 -SlotWaitSeconds 30
foreach ($file in 'tests/Srp.test.wang','tests/SrpLive.test.wang') {
    $case = @('test',$file,'--strict','-j','1')
    Invoke-BeProcess $w $case 90 -SlotWaitSeconds 30
    Invoke-BeProcess $w ($case + '--native') 90 -SlotWaitSeconds 30
}
```

以下是 [2026-12-20 第三批记录](verification-audit.md) 对应提交 `5b0da4d` 的历史结果。本轮文档合并未用当前 Release 重跑。

```
wang check src/tools/Srp.wang
  ok: 3 module(s), 123 function(s), 16 struct(s)

wang test tests/Srp.test.wang --quiet
  result: 11 passed, 0 skipped, 0 failed, 11 total

wang test tests/SrpLive.test.wang --quiet
  result: 6 passed, 0 skipped, 0 failed, 6 total

wang test tests/Srp.test.wang --native --quiet
  native: 11 passed, 0 failed, 0 unsupported, 1 file(s)

wang test tests/SrpLive.test.wang --native --quiet
  native: 6 passed, 0 failed, 0 unsupported, 1 file(s)
```

覆盖：解析往返、依赖顺序、循环/未知依赖拒绝、禁用步骤跳过、dry-run 不读不写、
失败不静默、双跑报告/清单字节一致、平台 capability、全处理器 if 链、live 真实 copy +
LZ4 封装落盘与解压回原文、缺失源/目录源/路径逃逸显式拒绝、strip 显式 `[blocked]`、
live 清单落盘 + sign 阻塞。

## 接线状态

- `[implemented]` 流程编排 / 排序 / 循环检测 / 报告 / 文本 / dry-run / 平台矩阵 /
  live 真实 copy 读写 / 真实 raw LZ4 `BE-LZ4-1` 封装与产物落盘。
- `[planned]` 真实签名、web wasm 打包、平台 SDK 调用。
- `[blocked]` strip（PE/ELF 符号/调试剥离写入器）、Android NDK、iOS Xcode 工具链。
- 未接入 `tools/be.ps1` / `scripts/pack.ps1` / `src/main.wang`。
