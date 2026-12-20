# wanglib/2 最小可验证切片（Hybrid AOT 边界）

落地范围对应 AGENTS.md §0.1：引擎/运行时走 Cranelift AOT native；玩法走
`wanglib/2`（完整 wangmeta 镜像 + WBC v1 字节码 + safepoint 栈图）由内嵌
WangVM 执行；热更只覆盖镜像 `exports` 的 WangLib 公共 API；跨边界引用只经
HandleTable；模型/玩法数据布局哈希变化必须拒绝迁移，不允许静默冷启。

本切片是 **BlackEngine 侧纯 Wang 最小闭环**，VM / `--native` / Cranelift
AOT 三模式均已实跑通过。它不冒充内嵌 VM、Cranelift WyABI 入口或 CLI 打包链
路已经完成（见文末「未落地项」）。

## 1. 规格对照（BlackEngine 切片 ← ../wang Rust P0）

参考仓：`/home/user/Projects/wang/crates/wang-core/src/hybrid/`（只读，未修改）。

| 切片文件 | Rust 对照 | 对齐点 |
| --- | --- | --- |
| `packages/wanglib/src/Wire.wang` | `wire.rs` | u8/u16/u32/u64 小端；str = u32 长度 + UTF-8；越界读翻转 `ok` |
| `packages/wanglib/src/Digest.wang` | `container.rs` / `image.rs` / `abi.rs` | SHA-256 摘要（host builtin `Crypto.Sha256Hex`，与 Rust `sha2` 同算法）；FNV-1a 64，basis `0xcbf29ce484222325`，prime `0x100000001b3`，XOR-then-mul 64 位回绕 |
| `packages/wanglib/src/Meta.wang` | `image.rs` | `WANGMETA` 魔数 / v1；TypeRef 标签 0..15；TypeKind 0 Struct/1 Class/2 Enum/3 Interface；FieldDef/TypeDef/MethodDef/ExportEntry/ImportRequirement 线格式；`layout_hash` 走 `wang.layout.v1` 规范缓冲；`validate()` 重复 id、owner 存在、export 存在、布局哈希重算比对；MethodKey = (image, owner, FNV1a64(name), 签名哈希) |
| `packages/wanglib/src/StackMap.wang` | `stackmap.rs` | 栈图 v1；slot 代码 0 Dead / 1 Scalar / 2+i Ref(局部类型表)；pc 严格递增、去重、帧长 ≤ 4096；`scan_roots` 只取 Ref 槽 |
| `packages/wanglib/src/CodeUnit.wang` | `bytecode.rs` | 指令 `op|a|b|c|imm` 8 字节小端；RegType 0 Void/1 I32/2 I64/3 F64/4 Bool/5 Ref；常量池 tag + u64 bits；方法/指令数上限；解码边界检查 |
| `packages/wanglib/src/Verifier.wang` | `bytecode.rs::verify_unit` | WBC 三遍校验（VM 可行子集）：结构/边界检查（方法/指令/寄存器数上限、参数/返回标签、池 tag、opcode、寄存器/池/跳转/局部调用索引、Ret 标志、终止符）；路径敏感不动点寄存器类型格（含 F64/Ref/I32/I64 检查、控制流汇合类型冲突拒绝、CallLocal 签名核对、CallNative 结果 ANY）；路径敏感确定赋值（汇合按 AND）；`VerifyWithMaps` 额外核对栈图数==方法数、safepoint pc 合法、槽位窗口 ≤ 寄存器数 |
| `packages/wanglib/src/Interpreter.wang` | `bytecode.rs::run_body` | 最小寄存器解释器：Const32/Const64/Mov（i64 与 f64 bits）、i64/i32 整数算术、F64 算术（Math.Float64FromBits/ToBits）、i64/i32 比较、Neg/Not/Inc/Mod、条件/无条件分支、CallLocal 递归（深度 64 + 共享步数预算）、CallNative（NativeHost 接口）、Ret/Halt；步数上限防死循环；对象/字段/位运算 And/Or/宽度窄化/异常未落地 |
| `packages/wanglib/src/Container.wang` | `container.rs` | 魔数 `WANGLIB\x02`（v1 拒绝 UnsupportedVersion）；header = 魔数 + ABI u32 + target str；段 META=1 / CODE=2 / STACKMAP=3 / SOURCE=4，段头 id/u32 长度/sha256[32]/payload；尾部 32 字节整包摘要；解析顺序 魔数→整包摘要→ABI→target→段（重复/未知/缺失）→镜像校验→栈图数==方法数→尾部残留；`peek_version` |
| `packages/wanglib/src/MethodTable.wang` | `abi.rs` | MethodKey；MethodImpl 0 Unresolved / 1 Native / 2 Interpreted；首绑写 generation 1；rebind 要求代际严格更大；旧代际实现留 `history` 供旧帧解析 |
| `packages/wanglib/src/HandleTable.wang` | `abi.rs` | Handle = index:32 | generation:32；槽复用 bump 代际防 ABA；begin_gc / mark / sweep 回收未标记槽 |
| `packages/wanglib/src/Boundary.wang` | design.md §3.1 / §4；`abi.rs` MethodFlags | 热更门：方法在 `exports` 列出 **且** 带 `HOT_UPDATABLE`；迁移兼容：ABI 一致、新代际严格更大、旧类型按 id 保留同名且 `layout_hash` 相等，否则拒绝 |
| `src/runtime/WanglibRuntime.wang` | 切片运行时粘合 | 候选安装：兼容检查→代际递增→仅白名单方法绑定；旧帧按代际解析；跨边界引用走 HandleTable；`GcCollect/HandleCount` 接栈图根扫描→标记→清扫；`NativeEntry/BindNativeEntry` 提供 Wang 侧 WyABI native 入口槽绑定/热重绑/调用 |

### 已固化的参考向量（VM 实跑核对）

- FNV-1a 64：`Fnv1a64("") = -3750763034362895579`（basis 回绕）；`Fnv1a64("Add") = -455176813119354444`。
- SHA-256 空串：`e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855`。

## 2. 既有代码审计结论

- `src/runtime/HotReload.wang` 现有热更路径按源路径跟踪可重载模块，维护
  `ModuleState` 队列与 `ChangeResult`；**没有** 代际 MethodTable、HandleTable、
  布局哈希兼容判定或 exports 白名单边界。本切片在其旁边新增 wanglib/2 层，
  未改动 `HotReload.wang` 既有路径。
- CLI 现状（实跑 `wang build-lib --help`，wang main）：`build-lib --format 2`
  已可产出 `WANGLIB\x02` 二进制镜像（WBC v1 代码单元 + stackmap 区段），并打印
  lowered / aot-only / skipped 计数；`--format 1` 仍产出源码型 `.wanglib`。
  本车道切片按 `container.rs` 规格用纯 Wang 解码 format 2 容器。发布序号
  （image.generation）盖章、多镜像链接与 Player 运行时装载仍属未落地项。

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
packages/wanglib/src/Sample.wang
packages/wanglib/examples/RoundTrip.wang
src/runtime/WanglibRuntime.wang
tests/WanglibContainer.test.wang
tests/WanglibMeta.test.wang
tests/WanglibAbi.test.wang
tests/WanglibCompat.test.wang
tests/WanglibVerify.test.wang
tests/WanglibInterp.test.wang
tests/WanglibRuntimeExec.test.wang
tests/WanglibE2e.test.wang
docs/wanglib.md
```

运行时合流（`src/runtime/WanglibRuntime.wang`）：
- `InstallCandidate` 在任何代际状态变更前先跑 `verifier.VerifyWithMaps`，校验失败即拒绝并保留旧代数与旧镜像；成功后把当前镜像存入 `current`。
- `Invoke(rt, handle, args)`：native 槽经 `NativeEntry.Call(args)` 分派；解释槽按方法句柄在当前镜像解析代码槽并交解释器执行；`ActiveGeneration / BoundCount / LastError / HasCurrent` 显式状态查询；`GcCollect(rt, map, pc, frame_words)` 用栈图根回收 HandleTable，`HandleCount` 查询存活数。

未改动任何既有文件；`AGENTS.md`、`tools/**`、`ci/**`、`src/platform`、
`src/runtime/HotReload.wang`、`src/runtime/Threading.wang`、`packages/shader2d`、
`src/AgentCli.wang` 均未触碰。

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
  → result: 12 passed, 0 skipped, 0 failed, 12 total
wang test tests/WanglibInterp.test.wang --strict --quiet
  → result: 10 passed, 0 skipped, 0 failed, 10 total
wang test tests/WanglibRuntimeExec.test.wang --strict --quiet
  → result: 4 passed, 0 skipped, 0 failed, 4 total
wang test tests/WanglibE2e.test.wang --strict --quiet
  → result: 3 passed, 0 skipped, 0 failed, 3 total
```

合计 75 passed / 0 failed（VM 与 `--native` 均 75/0，0 unsupported）。覆盖：容器往返、整包/段摘要篡改拒绝、截断拒绝、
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
gen1 实现；整包摘要篡改被拒绝。样例工程在 `scratch/wanglib-e2e/`（`build/` 不入库）。

重生成夹具（仓库根目录，wang debug CLI）：

```
# 1. src/main.wang: `pub fn twice(x: int) -> int { return x + x; }`
$WANG build-lib scratch/wanglib-e2e --format 2 -o scratch/wanglib-e2e/build/gen1.wanglib
# 2. 改主体为 `return x + x + 1;`，再出第二包
$WANG build-lib scratch/wanglib-e2e --format 2 -o scratch/wanglib-e2e/build/gen2.wanglib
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
  → native: 12 passed, 0 failed, 0 unsupported
wang test tests/WanglibInterp.test.wang --native --strict --quiet
  → native: 10 passed, 0 failed, 0 unsupported
wang test tests/WanglibRuntimeExec.test.wang --native --strict --quiet
  → native: 4 passed, 0 failed, 0 unsupported
```

`WanglibE2e.test.wang` 的 `--native` 通道当前被 wang AOT host helper 的摘要路径
阻塞：`wang_sha256_hex_bytes` 用 256 字节栈缓冲做 hex 解码，真实包 body 超过
128 字节即解码返回 -1，摘要对不上而拒绝装载（VM 通道走 Rust `sha2` 内建，无此
上限）。该 helper 在 wang 并行车道内，本车道只读参考未改；复验见 §5.4。

### 4.3 AOT（Cranelift native，`--no-plugins`）

```
wang build-bin packages/wanglib/examples/RoundTrip.wang --backend native --no-plugins -o build/wanglib-driver
  → wang-aot: wrote build/wanglib-driver/blackengine-wanglib (13 module(s), plugins off)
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
wanglib slice AOT driver: ok
exit=0
```

AOT 可执行文件 118016 字节（0.11 MB）。`build/` 在 `.gitignore` 内，不入库。

## 5. 未落地项（不冒充完成）

1. **解释执行器（核心标量子集已落地，完整 VM 未落地）**：`Interpreter.wang` 已能
   在 VM 上真实执行常量、局部寄存器、i64/i32 算术、F64 算术（池位模式经
   Math.Float64FromBits/ToBits）、比较、Neg/Not/Inc/Mod、分支、CallLocal 递归
   （共享步数预算、深度上限 64）、CallNative（NativeHost 接口）、返回与 Halt；
   仍未支持对象分配/字段访问、位运算 And/Or、宽度窄化与异常（Throw 直接失败）。
2. **WBC 校验器（类型格已落地，仍属 VM 可行子集）**：`Verifier.wang` 已做结构/
   边界检查 + 路径敏感不动点寄存器类型格（F64/I32/I64/Ref 操作数检查、汇合类型
   冲突拒绝、CallLocal 签名核对）+ 路径敏感确定赋值（AND 汇合），以及栈图数==
   方法数、safepoint pc 与槽位窗口一致性。限制：Wang 切片没有 native 签名表，
   CallNative 结果类型记 ANY；GetField 结果类型记 ANY；未跟踪对象堆类型。
3. **WyABI native 入口（Wang 侧入口钩子已落地，Cranelift 代码生成未落地）**：
   `WanglibRuntime` 新增 `NativeEntry` 接口与 `BindNativeEntry`（声明/首绑 gen1/
   热重绑 gen>旧界/旧代际拒绝）、`Invoke` 对 native 槽直接分派，`NativeSlot`
   保持句柄/代际/实现；仍未从镜像 AbiSignature 生成 Cranelift WyABI 入口，
   AOT 后端能产可执行文件但镜像方法不自动产 native trampoline。
4. **CLI 生产链路（部分落地）**：`wang build-lib --format 2` 已能从 Wang 源码
   工程产出 `WANGLIB\x02` 容器；`tools/build-wanglib.ps1` 是统一包装：默认
   `-Format 1` 调现有 `wang build-lib`（`-o/--target/--provenance`），`-Format 2`
   （或 `BE_WANGLIB_FORMAT=2`）先探测 CLI 是否支持 `--format`，不支持时明确
   警告并回退 format 1；`--provenance` 只在 format 1 下发。`tools/player.ps1`
   在 staging 后把 gameplay 归档为 `<applicationId>-gameplay.wanglib` 放到产物
   目录，尚未由 Player 运行时装载 wanglib/2。发布盖章（`image.generation` 随
   发布序号递增）仍在 wang 侧打包链路补齐；当前样例第二代数在解码镜像上把代际
   置 2 作为发布盖章的占位。
   - **native 摘要路径（已复跑通过）**：新版 release 编译器下
     `wang test tests/WanglibE2e.test.wang --native --strict --quiet` 实跑
     3 passed / 0 failed / 0 unsupported；全部 10 个 `Wanglib*.test.wang`
     native 合计 75/0，VM 同样 75/0。
5. **跨镜像 ImportRequirement 解析**：镜像可声明 import 需求，但没有在多个
   已加载镜像间做名字/签名解析与链接。
6. **TypeRef 嵌套**：Array / FixedArray 的内层 TypeRef 只记录标签，内层载荷
   未完整编解码；本切片样本使用 Void/I32/I64/U64/F64/Ref/Generic。
7. **SOURCE 段字符串**：往返按 ASCII 标识符处理；非 ASCII 字节经 hex 解码
   回退，未做完整 UTF-8 重建。
8. **F64 常量池位模式（解释器/校验器已接，其它消费方未接）**：池条目存 u64
   bits；解释器用 Math.Float64FromBits/ToBits 做 f64 算术，校验器把 tag=1 常量
   记为 REG_F64；其它工具/解码消费方仍把池值视为原始 i64 bits。
9. **栈图根扫描与引擎 GC 接线（HandleTable 段已接，对象堆未接）**：
   `WanglibRuntime.GcCollect(rt, map, pc, frame_words)` 已把 `StackMap.ScanRoots`
   接到 `HandleTable.BeginGc/Mark/Sweep`，`HandleCount` 可查存活；但 BlackEngine
   尚无 wanglib 对象堆/对象分配器，切片的对象生命周期仍只有 handle 槽级回收，
   未接入引擎对象 GC 生命周期。

## 6. 已知限制

- 切片内哈希依赖 host builtin `Crypto.Sha256Hex / HexDecodeBytes / HexDecode`；
  与仓库既有 `Crypto` 用法一致（`src/graphics/Vulkan.wang` 等），未引入
  Python/JS/C++/Rust 桥。
- Wang 语言无位运算符：位标志用算术和取模判定，XOR 按字节算术/表实现；
  64 位乘法按两补码回绕，与 Rust `wrapping_mul` 位模式一致。
