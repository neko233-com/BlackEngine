# 零运行时依赖（zero runtime）

本文定义 BlackEngine 的“零托管运行时依赖”到底断言什么、怎么验证、实测结果是什么。
一句话：**运行期不依赖托管/厂商运行时（CLR/Mono/JVM/Node/Python…）≠ 不需要构建工具链，也≠ 零 CRT。**

## 口径

| 说法 | 是否断言 |
|---|---|
| 产物运行时不加载 CLR / Mono / JVM / Node / Python 等托管或厂商运行时 | **是** |
| 产物运行时不依赖引擎源码目录、解释器、shader 编译器 | **是** |
| 产物不需要 VC++ Redistributable（vcruntime/msvcp/ucrt） | 按实测记录，见下文 |
| 产物零 CRT（连 Windows 自带 CRT 都不用） | **否**，不宣称 |
| 构建机不需要工具链 | **否**：构建需要 Wang CLI（Cranelift native AOT，无需 MSVC） |

构建期与运行期分开看：构建要 Wang 编译器；运行只要 Windows 的系统 DLL。

## 怎么验证

`scripts/verify_runtime.ps1` 是纯 PowerShell：直接用 .NET 读 PE 的 DOS/NT 头、节表和数据目录 [1]（导入表），
不需要 dumpbin / MSVC / 任何外部工具。它逐个列出 exe 导入的 DLL 并分类：

- `managed`：`clr.dll`、`coreclr.dll`、`mscoree.dll`、`mscorlib.dll`、`clrjit.dll`、`hostfxr/hostpolicy/nethost.dll`、`mono*.dll`、`jvm.dll`、`node.exe/libnode.dll`、`python*.dll`、`perl/ruby/php/lua*.dll`
- `crt`：`vcruntime*.dll`、`msvcp*.dll`、`msvcr*.dll`、`ucrtbase.dll`、`api-ms-win-crt-*.dll`、`concrt*.dll`
- `system`：`kernel32`、`user32`、`ws2_32`、`ntdll`、`api-ms-win-*`（非 crt）等 Windows 组件
- `other`：其余

规则：**只要出现 managed 就 FAIL**；crt 只记录、不判失败（本脚本管的是托管运行时，不是 CRT）。

```powershell
# 默认检查 build\be\blackengine.exe
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\verify_runtime.ps1

# 多个 exe，或传目录（展开为 *.exe）
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\verify_runtime.ps1 build\be\blackengine.exe build\editor\blackengine.exe
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\verify_runtime.ps1 build\be
```

输出一行机器可读摘要 + 每个导入的明细：

```
RUNTIME_VERIFY PASS targets=1 imports=3 managed=0 crt=1
```

退出码：`0` = PASS，`1` = FAIL（发现 managed/厂商运行时，或目标不可解析）。

## 实测结果（Windows x64，2026-12-10）

目标：`build\be\blackengine.exe`（native AOT，Cranelift，`--no-plugins`）

```
target: build\be\blackengine.exe  (x64, PE32+)
  [system]  kernel32.dll
  [system]  ws2_32.dll
  [crt]     msvcrt.dll
RUNTIME_VERIFY PASS targets=1 imports=3 managed=0 crt=1
```

结论：

- **托管运行时依赖：0。** 没有 CLR/Mono/JVM/Node/Python 等。
- **CRT 依赖：有 1 个，`msvcrt.dll`。** 不伪造“零 CRT”。
  - `msvcrt.dll` 是 **Windows 自带的旧版 C 运行时**（系统组件），不是 VC++ Redistributable。
  - 实测**没有** `vcruntime*.dll`、`msvcp*.dll`、`ucrtbase.dll`、`api-ms-win-crt-*.dll`，所以不需要安装 VC++ Redistributable。
  - 若将来链接方式改变、出现 `vcruntime/ucrt`，本脚本会把它们列为 `[crt]` 并更新本文，而不是悄悄改口径。

## 最小验收用例

`tests/verify_runtime.test.ps1`（PowerShell；仓库测试跑器是 Wang，所以 `be test` 不会自动收它，需直接跑）：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tests\verify_runtime.test.ps1
```

它覆盖三条：

1. 真实产物 `build\be\blackengine.exe` → PASS、退出码 0；
2. 合成 PE（只导入 `kernel32.dll`）→ PASS；
3. 合成 PE（导入 `mscoree.dll` / `coreclr.dll`）→ **FAIL**、退出码 1，并点名违规 DLL。

第 3 条是关键：证明检测不是“永远 PASS”的空检查。

## 已知边界

- 只解析 PE 的**静态导入表**（数据目录 [1]）。**delay-load 导入表（[13]）未解析**；当前产品没有 delay-load 依赖，若将来引入需扩展脚本。
- 只对 PE（Windows）有效；wasm（web 目标）产物不在此脚本范围。
- 静态链接进来的运行时代码无法从导入表看出；本脚本证明的是“不导入托管运行时”，不是“二进制里绝无相关代码”。
- 判定基于 DLL 文件名模式，`$RuntimePatterns` 在脚本顶部，可直接追加。
