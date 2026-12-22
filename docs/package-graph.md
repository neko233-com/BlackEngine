# 依赖图 JSON 与包检查

`wang` 已内置 `package-graph` 子命令，直接打印本地模块与包的依赖图 JSON。BlackEngine 只做跨平台包装与严格校验，不重写解析器。

## 1. Wang 原生命令

```powershell
# 仓库任意本地包
../wang/target/debug/wang package-graph . --json
../wang/target/debug/wang package-graph packages/i18n --json
../wang/target/debug/wang package-graph . --json --portable
../wang/target/debug/wang package-graph . --json --declarations
```

- `--json`：紧凑单行输出，否则 pretty JSON。
- `--portable`：输出 `wang-package-graph/portable-1`，用 `{kind, root, file}` 位置身份替代不透明 ID，适合比较不同 checkout。
- `--declarations`：附加每个包的声明列表，格式 `wang-package-graph/declarations-1`；不能与 `--portable` 同用。
- 普通格式 `wang-package-graph/1`：`entry`、`packages[{id,root,name,version,lock_sha256}]`、`modules[{id,package,kind,file,imports[{alias,target}]}]`。嵌入标准库模块 `package` 为 `null`、`kind=embedded`。

## 2. BlackEngine 包装

```powershell
pwsh -NoProfile -File tools/package-graph.ps1 -Path . [-Portable] [-Declarations] [-OutFile graph.json]
pwsh -NoProfile -File tools/be.ps1 deps [PATH] [-Portable] [-Declarations] [-OutFile FILE]
```

`tools/package-graph.ps1` 经 `Invoke-BeProcess` 调用本机 Wang 编译器，随后严格校验：

- 输出是合法 JSON，无重复键；
- `format` 与标志匹配（`wang-package-graph/1` / `portable-1` / `declarations-1`）；
- `ok=true`；
- 模块 ID/身份唯一，所有 import 目标和 `entry` 都能在模块表中解析，本地模块必须有包；
- 路径不存在或编译器非零退出直接报错（非零退出码）。

`be deps` 是同一工具的入口，默认检查仓库根。

## 3. 验收

```powershell
pwsh -NoProfile -File tools/test-package-graph.ps1
```

25 项断言：引擎图、portable 图、declarations 图、`packages/i18n`、`packages/text-animation`、缺失路径拒绝、`-OutFile` 写入回读。
依赖图 JSON 也用于构建缓存键（`scripts/build-cache.ps1` 通过 `--portable` 读取模块哈希清单）。
