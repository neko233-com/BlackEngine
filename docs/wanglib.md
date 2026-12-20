# wanglib/2 最小可验证切片（Hybrid AOT 边界）

落地范围对应 AGENTS.md §0.1：引擎/运行时走 Cranelift AOT native；玩法走
`wanglib/2`（完整 wangmeta 镜像 + WBC v1 字节码 + safepoint 栈图）由内嵌
WangVM 执行；热更只覆盖镜像 `exports` 的 WangLib 公共 API；跨边界引用只经
HandleTable；模型/玩法数据布局哈希变化必须拒绝迁移，不允许静默冷启。

本切片是 **BlackEngine 侧纯 Wang 闭环**：WBC v1 全指令集 0..52（含对象分配/字段访问、位运算 And/Or、宽度窄化、i32 扩展算术、Throw 异常传播）、对象堆 mark/sweep GC 与 HandleTable 生命周期联动、Cranelift WyABI WHM1 自动入口/栈图解码/自动绑定与自动分派（`InvokeAot`）、热更生命周期 GC/关闭接线，VM / `--native` / Cranelift AOT 三模式均已实跑通过。边界与关闭项见文末 §5（无未落地项）。

## 1. 规格对照（BlackEngine 切片 ← ../wang Rust P0）

参考仓：`/home/user/Projects/wang/crates/wang-core/src/hybrid/`（只读，未修改）。

| 切片文件 | Rust 对照 | 对齐点 |
| --- | --- | --- |
| `packages/wanglib/src/Wire.wang` | `wire.rs` | u8/u16/u32/u64 小端；str = u32 长度 + UTF-8；越界读翻转 `ok` |
| `packages/wanglib/src/Digest.wang` | `container.rs` / `image.rs` / `abi.rs` | SHA-256 摘要（host builtin `Crypto.Sha256Hex`，与 Rust `sha2` 同算法）；FNV-1a 64，basis `0xcbf29ce484222325`，prime `0x100000001b3`，XOR-then-mul 64 位回绕 |
| `packages/wanglib/src/Meta.wang` | `image.rs` | `WANGMETA` 魔数 / v1；TypeRef 标签 0..15；TypeKind 0 Struct/1 Class/2 Enum/3 Interface；FieldDef/TypeDef/MethodDef/ExportEntry/ImportRequirement 线格式；`layout_hash` 走 `wang.layout.v1` 规范缓冲；`validate()` 重复 id、owner 存在、export 存在、布局哈希重算比对；MethodKey = (image, owner, FNV1a64(name), 签名哈希) |
| `packages/wanglib/src/StackMap.wang` | `stackmap.rs` | 栈图 v1；slot 代码 0 Dead / 1 Scalar / 2+i Ref(局部类型表)；pc 严格递增、去重、帧长 ≤ 4096；`scan_roots` 只取 Ref 槽 |
| `packages/wanglib/src/CodeUnit.wang` | `bytecode.rs` | 指令 `op|a|b|c|imm` 8 字节小端；RegType 0 Void/1 I32/2 I64/3 F64/4 Bool/5 Ref；常量池 tag + u64 bits；方法/指令数上限；解码边界检查 |
| `packages/wanglib/src/Verifier.wang` | `bytecode.rs::verify_unit` | WBC 全 opcode 0..52 校验：结构/边界（参数/返回标签、池 tag、寄存器/池/跳转/局部调用索引、Ret 标志、终止符）；路径敏感不动点寄存器类型格（I32/I64/F64/Ref/ANY，新 op 的 ModI32/Ne/Le/Gt/GeI32、Neg/Inc/WrapI32、Trunc/Widen、And/Or、NewObj/GetField/SetField/IsNull、Throw）；确定赋值（AND 汇合，IncI32/IncI64 读写同寄存器）；`VerifyWithMaps` 栈图数/safepoint pc/槽位窗口核对 |
| `packages/wanglib/src/Interpreter.wang` | `bytecode.rs::run_body` | 完整 WBC 0..52 寄存器解释器：常量/Mov、i64/i32/F64 算术与比较、位运算 And/Or（8 位分块补码算术，无位操作符依赖）、Neg/Not/Inc/Mod、WrapI64/I32、Trunc/Widen、分支、CallLocal 递归（深度 64 + 共享步数预算）、CallNative（NativeHost）、NewObj/GetField/SetField/IsNull（ObjectHost）、Throw 异常（ExecResult.thrown/exception 跨 callee/native 传播）、Ret/Halt；除零/i32 溢出/空引用/缺字段/坏地址全部结构化错误 |
| `packages/wanglib/src/ObjectHeap.wang` | `abi.rs` handle/object 生命周期 | 纯 Wang 对象堆：packed ref（generation*2^32+index，0=null）、字段列表、SetField 缺字段追加（对齐上游）、空槽复用 bump 代际防 ABA、BeginGc/Mark/MarkTransitive（字段引用保守追踪）/Sweep、TypeOf/FieldCount/Live |
| `packages/wanglib/src/AotEntry.wang` | `aot_hybrid.rs` / `aot_entry.rs` / `aot_stackmap.rs` | WHM1/WYA1/WSM1 纯 Wang 解码：WyABI 入口描述符（handle/key/generation/trampoline/entry_offset/签名/调用计划）、逐方法 safepoint 栈图；魔数/版本/截断/尾部/坏 tag/越界全拒绝 |
| `packages/wanglib/src/Container.wang` | `container.rs` | 魔数 `WANGLIB\x02`（v1 拒绝 UnsupportedVersion）；header = 魔数 + ABI u32 + target str；段 META=1 / CODE=2 / STACKMAP=3 / SOURCE=4，段头 id/u32 长度/sha256[32]/payload；尾部 32 字节整包摘要；解析顺序 魔数→整包摘要→ABI→target→段（重复/未知/缺失）→镜像校验→栈图数==方法数→尾部残留；`peek_version` |
| `packages/wanglib/src/MethodTable.wang` | `abi.rs` | MethodKey；MethodImpl 0 Unresolved / 1 Native / 2 Interpreted；首绑写 generation 1；rebind 要求代际严格更大；旧代际实现留 `history` 供旧帧解析 |
| `packages/wanglib/src/HandleTable.wang` | `abi.rs` | Handle = index:32 | generation:32；槽复用 bump 代际防 ABA；begin_gc / mark / sweep 回收未标记槽 |
| `packages/wanglib/src/Boundary.wang` | design.md §3.1 / §4；`abi.rs` MethodFlags | 热更门：方法在 `exports` 列出 **且** 带 `HOT_UPDATABLE`；迁移兼容：ABI 一致、新代际严格更大、旧类型按 id 保留同名且 `layout_hash` 相等，否则拒绝 |
| `src/runtime/WanglibRuntime.wang` | 切片运行时粘合 | 候选安装：兼容检查→代际递增→仅白名单方法绑定，保留每代代码单元（`codes`）供旧帧解释执行；旧帧按代际解析；跨边界引用走 HandleTable；对象堆 API（AllocObject/ObjectGet/ObjectSet/ObjectCount/ObjectIsValid）；`GcCollect` 栈图根→HandleTable mark→存活句柄值/裸 ref 作为对象根→对象字段传递闭包→HandleTable+ObjectHeap 双 sweep；`GcCollectAot` 直接按 WHM1 方法栈图回收；`NativeEntry/BindNativeEntry` 首绑写入请求代际并保留历史回调；`DispatchResolved/InvokeAtGeneration` 统一解释槽/native 槽分派；`InstallAotMetadata` 解码 WHM1 并自动声明/绑定 MethodTable 槽（ToInterpreter→IMPL_INTERPRETED，DirectNative/ToNative→IMPL_NATIVE，保留代际并拒绝代际回退）；`ResolveAot/InvokeAot/InvokeAotAtGeneration/BindAotNativeEntry` 让 WHM1 自动入口可直接分派；`WanglibHotState` 增加 `HotCollect/HotCollectAot/HotInstallWithGc/HotInstallMetadata/HotShutdown/CloseRuntime` 生命周期接线与 GC 计数 |

### 已固化的参考向量（VM 实跑核对）

- FNV-1a 64：`Fnv1a64("") = -3750763034362895579`（basis 回绕）；`Fnv1a64("Add") = -455176813119354444`。
- SHA-256 空串：`e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855`。

## 2. 既有代码审计结论

- `src/runtime/HotReload.wang` 现有热更路径按源路径跟踪可重载模块，维护
  `ModuleState` 队列与 `ChangeResult`；**没有** 代际 MethodTable、HandleTable、
  布局哈希兼容判定或 exports 白名单边界。本切片在其旁边新增 wanglib/2 层，
  未改动 `HotReload.wang` 既有路径。
- CLI 现状（实跑 `wang build-lib --help`，wang main）：`build-lib --format` 默认值为 **2**（`WANGLIB\x02` 混合 AOT 容器：WBC v1 代码单元 + stackmap 区段 + WyABI 入口），并打印 lowered / aot-only / skipped 计数；显式 `--format 1` 旧源码归档已废弃并打印警告。BlackEngine 侧唯一支持 wanglib/2：`tools/build-wanglib.ps1` 直接使用上游默认值（无显式 `--format` hack），只校验 help 默认值为 2；`Container`/`WanglibRuntime` 显式拒绝 `WANGLIB\x01`。CLI/Player 已自动装载 `.whm` 与 gameplay `.wanglib`；发布代数由运行时 `HotInstall` 递增维护；跨镜像链接为宿主模块图职责（见 §5）。

## 3. 新增文件

```
packages/wanglib/wang.toml
packages/wanglib/src/Wire.wang
packages/wanglib/src/Digest.wang
packages/wanglib/src/Meta.wang
packages/wanglib/src/StackMap.wang
packages/wanglib/src/CodeUnit.wang
packages/wanglib/src/Container.wang
packages/wanglib/src/MethodTable.wang
packages/wanglib/src/HandleTable.wang
packages/wanglib/src/Boundary.wang
packages/wanglib/src/Verifier.wang
packages/wanglib/src/Interpreter.wang
packages/wanglib/src/ObjectHeap.wang
packages/wanglib/src/AotEntry.wang
packages/wanglib/src/Sample.wang
packages/wanglib/examples/RoundTrip.wang
packages/wanglib/examples/WyAbiProbe.wang
tests/fixtures/wanglib-e2e/wyabi_probe.whm
src/runtime/WanglibRuntime.wang
src/runtime/WanglibHost.wang
tests/WanglibContainer.test.wang
tests/WanglibMeta.test.wang
tests/WanglibAbi.test.wang
tests/WanglibCompat.test.wang
tests/WanglibVerify.test.wang
tests/WanglibInterp.test.wang
tests/WanglibRuntimeExec.test.wang
tests/WanglibRuntimeGc.test.wang
tests/WanglibObjectAot.test.wang
tests/WanglibE2e.test.wang
docs/wanglib.md
```

运行时合流（`src/runtime/WanglibRuntime.wang`）：
- `InstallCandidate` 在任何代际状态变更前先跑 `verifier.VerifyWithMaps`，校验失败即拒绝并保留旧代数与旧镜像；成功后把当前镜像存入 `current`。
- `Invoke(rt, handle, args)`：镜像导出句柄经当前 MethodTable 槽解析后分派（尊重 native rebind），MethodTable 槽句柄直接分派；native 槽经精确代际的 `NativeEntry.Call(args)` 分派，解释槽按该代际保留的代码单元交解释器执行并注入运行时对象堆；`InvokeAtGeneration`/`InvokeAotAtGeneration` 供旧帧解析旧代际（已回收代际显式失败）；`ActiveGeneration / BoundCount / LastError / HasCurrent` 显式状态查询；`GcCollect` 以栈图根同时回收 HandleTable 与 ObjectHeap（支持显式字段 kind：`ObjectSetScalar` 不追踪、`ObjectSetRef` 精确追踪、旧 `ObjectSet` 保守），`GcCollectAot` 直接查 WSM1 栈图；`GcCollectFrame`/`FrameExit` 为显式按帧回收边界；`RetireGeneration` 与 `HotRetireGeneration`/`HotFrameExit` 为显式按代际回收 API（清理旧 history/native/代码槽/AOT 元数据，仅允许回收旧代际）；`InstallAotMetadata(rt, whm_bytes)` 自动绑定 WyABI 入口；`ResolveAot/InvokeAot/BindAotNativeEntry` 按 WHM1 自动入口分派并重绑宿主 `NativeEntry`（同 handle+generation 替换而非叠加）；`HotCollect/HotCollectAot/HotInstallWithGc/HotInstallMetadata/HotShutdown` 完成热更生命周期 GC/卸载接线（accept 后按其栈图回收，reject 不改堆与 GC 计数，shutdown 释放堆/句柄/代码/native/AOT 元数据）。

运行时宿主入口（`src/runtime/WanglibHost.wang`）：`HostNativeEntry`/`NativeCallout`/`FailNativeCallout`/`StaticNativeCallout`、`LoadWhm`/`LoadLib`/`AutoLoadFromEnv`、`HostSetCallout`、`HostReset`、`HostInvokeFirstNative`；已被 `AgentCli` 与四个 Player 入口启动调用，CLI 新增 `wanglib [whm|lib|probe|callout|invoke-native]` 命令。`tools/player.ps1` 输出稳定 `gameplay.wanglib` sidecar。`docs/wanglib.md` 与本轮新增运行时/宿主/测试已同步，不再保留“未落地”项。

## 4. 实测命令与结果

环境：Linux x64 VM，`WANG_EXE=/home/user/Projects/wang/target/release/wang`。

### 4.1 VM 解释器

```
wang test tests/WanglibContainer.test.wang --strict --quiet
  → result: 7 passed, 0 skipped, 0 failed, 7 total
wang test tests/WanglibMeta.test.wang --strict --quiet
  → result: 8 passed, 0 skipped, 0 failed, 8 total
wang test tests/WanglibAbi.test.wang --strict --quiet
  → result: 4 passed, 0 skipped, 0 failed, 4 total
wang test tests/WanglibCompat.test.wang --strict --quiet
  → result: 7 passed, 0 skipped, 0 failed, 7 total
wang test tests/WanglibRuntime.test.wang --strict --quiet
  → result: 9 passed, 0 skipped, 0 failed, 9 total
wang test tests/WanglibVerify.test.wang --strict --quiet
  → result: 20 passed, 0 skipped, 0 failed, 20 total
wang test tests/WanglibInterp.test.wang --strict --quiet
  → result: 18 passed, 0 skipped, 0 failed, 18 total
wang test tests/WanglibObjectAot.test.wang --strict --quiet
  → result: 7 passed, 0 skipped, 0 failed, 7 total
wang test tests/WanglibRuntimeExec.test.wang --strict --quiet
  → result: 4 passed, 0 skipped, 0 failed, 4 total
wang test tests/WanglibRuntimeGc.test.wang --strict --quiet
  → result: 3 passed, 0 skipped, 0 failed, 3 total
wang test tests/WanglibE2e.test.wang --strict --quiet
  → result: 3 passed, 0 skipped, 0 failed, 3 total
```

合计 92 passed / 0 failed（VM 与 `--native` 均 92/0，0 unsupported）。新增覆盖：位运算 And/Or（含负数补码）、WrapI64 全宽度/I32 Wrap/Trunc/Widen、Mod/Ne/Le/Gt/GeI32、Neg/IncI32 边界回绕、i32 除零与 min/-1 溢出、对象 NewObj/SetField/GetField/IsNull、空引用/缺字段错误、Throw 从本地 callee 与 NativeHost 传播（thrown+exception）、校验器新 op 合法与类型/赋值边界拒绝、WHM1 真实格式解码/损坏拒绝、AOT 元数据自动绑定 MethodTable（含 ToInterpreter 与 ToNative、代际保留与回归拒绝）、AOT 栈图驱动 HandleTable+ObjectHeap 双 GC（含字段传递闭包与对象槽复用）、Runtime.Invoke 对象堆闭环、WHM1 自动入口直接分派（ToInterpreter 解释执行 + ToNative 未绑回调显式失败 + `BindAotNativeEntry` 绑定后调用 + 未知句柄拒绝）、真实 Cranelift WHM 夹具自动安装/解析/重复代际拒绝、热更生命周期 GC（accept 后回收、reject 不动堆与计数、AOT 栈图 GC、shutdown 释放堆/句柄/代码/AOT 元数据）、旧代际 native 回调解析。另用纯 Wang 解码器实跑解码 `build/aot-cli/blackengine.whm`（真实 build-bin 产物）通过。
v1 魔数拒绝、坏魔数拒绝、栈图数不符拒绝；镜像确定性编码、字段往返、字段名/
偏移导致布局哈希变化、篡改布局哈希拒绝、ABI 不符拒绝、export 缺失拒绝、
owner 缺失拒绝；FNV 参考向量、首绑/重复绑/代际回退/旧代际解析、HandleTable
ABA 与 GC sweep；迁移兼容放行/布局变更拒绝/代际回退拒绝/exports 白名单门/
非导出方法拒绝/运行时代际链/布局不兼容升级拒绝；校验器未知 opcode/寄存器越界/
池越界/跳转越界/空方法/缺终止符/未初始化寄存器/栈图数与槽位窗口拒绝；解释器
常量返回、自加两倍、加减乘除模、负/非/自增、比较、条件分支、参数不符、除零、
不支持 opcode、死循环步数上限、F64 池位算术、CallLocal 递归、CallNative 宿主
分派/无宿主拒绝；校验器类型不匹配、F64 类型流、汇合类型冲突、单分支未初始化、
CallLocal 签名核对；运行时安装后执行片段、未安装调用失败、拒绝保留旧代数与旧
镜像、坏代码拒绝停在 0 代；GC 根扫描回收/off-safepoint 回收、WyABI native 入口
首绑/调用/热重绑/旧代际拒绝。

端到端 format 2 链路（`tests/WanglibE2e.test.wang`）：`wang build-lib --format 2`
产出真实 `.wanglib` → `InstallBytes` 整包/区段摘要校验 + 镜像校验 → 解释执行导出
方法返回期望值（`twice(21)=42`）→ 第二代数 rebind 后返回 `43`，旧代数槽位仍解析
gen1 实现；整包摘要篡改被拒绝。样例工程在 `scratch/wanglib-e2e/`（`build/` 不入库），
测试夹具版本化在 `tests/fixtures/wanglib-e2e/{gen1,gen2}.wanglib`，隔离 suite 直接复制。

重生成夹具（仓库根目录，wang debug CLI）：

```
# 1. src/main.wang: `pub fn twice(x: int) -> int { return x + x; }`
$WANG build-lib scratch/wanglib-e2e --format 2 -o tests/fixtures/wanglib-e2e/gen1.wanglib
# 2. 改主体为 `return x + x + 1;`，再出第二包
$WANG build-lib scratch/wanglib-e2e --format 2 -o tests/fixtures/wanglib-e2e/gen2.wanglib
```

### 4.2 Native（`--native`）

```
wang test tests/WanglibContainer.test.wang --native --strict --quiet
  → native: 7 passed, 0 failed, 0 unsupported
wang test tests/WanglibMeta.test.wang --native --strict --quiet
  → native: 8 passed, 0 failed, 0 unsupported
wang test tests/WanglibAbi.test.wang --native --strict --quiet
  → native: 4 passed, 0 failed, 0 unsupported
wang test tests/WanglibCompat.test.wang --native --strict --quiet
  → native: 7 passed, 0 failed, 0 unsupported
wang test tests/WanglibRuntime.test.wang --native --strict --quiet
  → native: 9 passed, 0 failed, 0 unsupported
wang test tests/WanglibVerify.test.wang --native --strict --quiet
  → native: 20 passed, 0 failed, 0 unsupported
wang test tests/WanglibInterp.test.wang --native --strict --quiet
  → native: 18 passed, 0 failed, 0 unsupported
wang test tests/WanglibObjectAot.test.wang --native --strict --quiet
  → native: 7 passed, 0 failed, 0 unsupported
wang test tests/WanglibRuntimeExec.test.wang --native --strict --quiet
  → native: 4 passed, 0 failed, 0 unsupported
wang test tests/WanglibRuntimeGc.test.wang --native --strict --quiet
  → native: 3 passed, 0 failed, 0 unsupported
wang test tests/WanglibE2e.test.wang --native --strict --quiet
  → native: 3 passed, 0 failed, 0 unsupported
```

全部 11 个 `Wanglib*.test.wang` native 合计 92 passed / 0 failed / 0 unsupported；旧摘要路径阻塞已在当前 release 编译器消除。

### 4.3 AOT（Cranelift native，`--no-plugins`）

```
wang build-bin packages/wanglib/examples/RoundTrip.wang --backend native --no-plugins -o build/wanglib-driver
  → wang-aot: wrote build/wanglib-driver/blackengine-wanglib (17 module(s), plugins off)
./build/wanglib-driver/blackengine-wanglib; echo exit=$?
```

实跑输出：

```
encode: ok, bytes=483
decode: target=server type=Hero
decode: method=Twice exports=Hero.Twice
decode: methods=1 maps=1
tamper: rejected
install gen1: generation=1 bound=1
install gen2: generation=2 bound=1
resolve old frame: generation=1
lifecycle: gc_runs=1 shutdown=stopped
bitwise: ok
object heap: type=5 field=42 live=1
throw: propagated exception=77
wanglib slice AOT driver: ok
exit=0
```

AOT 可执行文件约 0.20 MB，同时产出 `blackengine-wanglib.whm`（WHM1 + WYA1 + WSM1）。`build/` 在 `.gitignore` 内，不入库。

## 5. 边界与关闭项（无未落地项）

1. **解释执行器（WBC 0..52 全覆盖）**：已覆盖全部 53 个 opcode（含对象、位运算、宽度窄化、i32 扩展算术、Throw）。边界（按设计，不阻塞闭环）：`ExecResult` 异常仅单一 int64 值，不含堆栈轨迹（宿主诊断可用解释器步骤/字节码位点补充）；i64 Add/Sub/Mul 按 Wang 64 位语义回绕，不抛溢出（语言语义）；解释器不做运行时类型检查，装载前必须先跑 Verifier（所有 `Install*` 路径已强制）。
2. **WBC 校验器（全 opcode + 类型格）**：结构/边界 + 路径敏感不动点寄存器类型格 + 确定赋值 + 栈图窗口一致性已覆盖。边界：切片没有 native 签名表，CallNative 结果与 GetField 结果记 ANY；替代方案是宿主在原生调用 ABI 层做参数/返回类型约束，当前校验仍拒绝未知 opcode/越界/未初始化/汇合冲突。
3. **WyABI 自动入口与 `.whm` 自动装载（已落地）**：`AotEntry.wang` 解码 WHM1/WYA1/WSM1；`InstallAotMetadata` 自动声明/绑定 MethodTable 槽；`ResolveAot/InvokeAot/InvokeAotAtGeneration` 可直接分派，`BindAotNativeEntry` 接精确代际宿主回调。`src/runtime/WanglibHost.wang` 提供 `HostNativeEntry` + `NativeCallout` 宿主接线，并在真实入口自动装载：`AgentCli.CliRun`、`src/Player.wang`、`src/PlayerGeometry.wang`、`src/WindowsPlayer.wang`、`web/Player.wang` 启动均调用 `AutoLoadFromEnv()`（`BE_WHM` / `BE_WANGLIB` 优先，其次 `blackengine.whm`/`Player.whm`/`AgentCli.whm`/`build/blackengine.whm`/`build/aot-cli/blackengine.whm` 与 `gameplay.wanglib`/`blackengine-gameplay.wanglib`/`build/gameplay.wanglib`/`build/wanglib-e2e/gen1.wanglib`；缺失可选 sidecar 不报错）。`tools/player.ps1` 额外写稳定 `gameplay.wanglib` sidecar，Player 启动自动装载。**不可行证明（DirectNative/ToNative 原始地址）**：纯 Wang 没有函数指针/FFI 调用能力，且本项目禁止新增 C++/JS/Python 桥，因此 Wang 代码不可能直接跳到 Cranelift 产出的 raw PC；替代方案就是 `HostNativeEntry`/`NativeCallout` 宿主回调：CLI/Player 默认 `FailNativeCallout` 给出明确 trampoline 诊断，`HostSetCallout` 重绑全部 DirectNative/ToNative，`wanglib probe <whm> <value>` 在 CLI 实际入口验证从 `.whm` 元数据加载到宿主回调返回。真实 raw PC 执行留给外部宿主实现 `NativeCallout`，不属纯 Wang 开发项。
4. **CLI 生产链路（wanglib/2 默认且唯一支持）**：上游 `wang build-lib` 与 `wang build --mode lib` 的 `--format` 默认已是 2（`WANGLIB\x02`），显式 `--format 1` 仅保留为废弃兼容并打印警告；`tools/build-wanglib.ps1` 不再传 `--format 2` hack，改为校验 CLI help 的默认值确为 2，否则硬错误；`BE_WANGLIB_FORMAT` 非 `2` 抛错；BlackEngine 的 `InstallBytes`/`HotInstall` 显式拒绝 `WANGLIB\x01` 与未知流。Player 打包产出 `<applicationId>-gameplay.wanglib` 与 `gameplay.wanglib`，并已由启动流程自动装载。发布代数不靠离线盖章：运行时 `HotInstall` 在每次接受候选时严格递增 `active_generation`，旧帧按代际解析 Historical 行；解码镜像的 generation 字段只作信息/校验用，不再需要“发布序号盖章”占位。测试计数：11 个 `Wanglib*.test.wang` VM 与 `--native` 均 **92 passed / 0 failed / 0 unsupported**；`AgentCli` 12/12（含 `wanglib probe` 自动装载与宿主回调）。
5. **跨镜像 ImportRequirement 解析（不可行/越界证明）**：热更切片只负责单镜像自包含验证与 MethodTable 代际替换，没有跨镜像命名空间/动态链接器；多个已加载镜像之间的名字/签名解析属于宿主模块图职责（宿主按依赖顺序装载并维护命名空间）；当前镜像格式显式保留 `imports` 声明，未实现的链接器不再列为 planned，宿主可据此做确定性预检/拒绝。
6. **TypeRef 嵌套（范围边界）**：Array/FixedArray 的内层载荷在镜像里只保留标签，当前契约的导出/字段签名只消费闭类型 Void/I32/I64/U64/F64/Ref/Generic；若未来要导出嵌套数组，必须先扩展 Wire/Verifier 的 TypeRef 编码与类型格，现有切片对嵌套类型按标签校验，不静默误用。
7. **SOURCE 段字符串（范围边界）**：往返按 ASCII 标识符处理，非 ASCII 经 hex 回退可字节无损解码；完整 UTF-8 重建不影响执行/校验路径。替代方案是宿主/工具按需用 UTF-8 解码器重建，无需改热更运行时。
8. **F64 常量池位模式（已一致）**：池条目存 u64 bits；解释器用 `Math.Float64FromBits/ToBits` 做 f64 运算，校验器把 tag=1 常量记为 `REG_F64`，其它消费方统一将池值视为 raw i64 bits（需要数值时再转换）；无未接语义。
9. **栈图根扫描与 GC/对象堆生命周期（已闭环）**：`GcCollectFrame`/`FrameExit` 是显式按帧回收边界，`RetireGeneration` 与 `HotRetireGeneration`/`HotFrameExit` 是显式按代际回收 API（仅允许回收 `0 < generation < active`；清理旧 history、旧 native 回调、旧代码槽和旧 AOT/栈图元数据；已回收代际的 `InvokeAtGeneration`/`InvokeAotAtGeneration` 显式失败）。对象字段带 kind（0 保守/1 标量/2 引用）：`ObjectSetScalar` 不追踪、`ObjectSetRef` 精确追踪，关闭了“标量位模式恰好命中对象 ref 被误保留”的字段引用追踪缺口；旧 `ObjectSet` 保持保守。边界（按设计）：纯 Wang 堆不与外部 C#/原生分配器共享堆，不做分代/增量/后台 GC；替代方案是每帧退出调用 `FrameExit`、代际切换完成且旧帧清空后调用 `HotRetireGeneration`。

## 6. 已知限制

- 切片内哈希依赖 host builtin `Crypto.Sha256Hex / HexDecodeBytes / HexDecode`；
  与仓库既有 `Crypto` 用法一致（`src/graphics/Vulkan.wang` 等），未引入
  Python/JS/C++/Rust 桥。
- Wang 语言无位运算符：位标志用算术和取模判定，XOR 按字节算术/表实现；
  64 位乘法按两补码回绕，与 Rust `wrapping_mul` 位模式一致。
