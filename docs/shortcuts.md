# Editor shortcuts — 设计 / 契约 / 验证

模块：`src/editor/shortcuts.wang`。测试：`tests/shortcuts.test.wang`。

## 契约（纯 Wang，显式状态）

Wang 无函数指针：chord 解析成规范文本，registry 把 chord 映射到**命令 id 字符串**，
编辑器层用 if/else 链把 id 应用到 `EditorState`。Registry 由调用方显式传入，无全局可变单例。
无墙钟、无随机源；本模块不写文件（唯一的写文件可能来自 `build_panel.build`，由 dry-run 关掉）。

```wang
pub class KeyChord { mods: int64; key: string; valid: bool; error: string; }
pub fn parse(text: string) -> KeyChord
pub fn to_text(c: KeyChord) -> string
pub fn chord_new(mods: int64, key: string) -> KeyChord

pub fn registry_new() -> ShortcutRegistry
pub fn registry_defaults() -> ShortcutRegistry
pub fn install_builtins(reg: ShortcutRegistry) -> int64
pub fn register(reg: ShortcutRegistry, chord: KeyChord, command_id: string, source: string) -> string
pub fn register_text(reg: ShortcutRegistry, text: string, command_id: string, source: string) -> string
pub fn resolve(reg: ShortcutRegistry, chord: KeyChord) -> string       // id | "none"
pub fn resolve_text(reg: ShortcutRegistry, text: string) -> string
pub fn stats(reg: ShortcutRegistry) -> ShortcutStats
pub fn stats_text(reg: ShortcutRegistry) -> string
pub fn serialize(reg: ShortcutRegistry) -> string
pub fn deserialize(text: string) -> ShortcutRegistry

pub fn context_new(platform: string, scenes: List<string>, variants: List<string>,
                   output: string, compress: bool, dry_run: bool) -> DispatchContext
pub fn dispatch(reg: ShortcutRegistry, chord: KeyChord, ctx: DispatchContext) -> CommandResult
pub fn dispatch_text(reg: ShortcutRegistry, text: string, ctx: DispatchContext) -> CommandResult
```

### 规范化

- `mods` 用整数位标志模拟：`ctrl=1`、`shift=2`、`alt=4`（Wang 无位运算，用 `%` 判定）。
- ASCII 小写化用固定 `replace` 链（Wang 无 `byte_at` / `to_lower`）。
- `parse` 对修饰键顺序不敏感、大小写不敏感：
  `ctrl+k` ≡ `CTRL+K` ≡ `Ctrl+K`；`Shift+Ctrl+B` ≡ `ctrl+shift+b`。
- `to_text` 固定输出 `ctrl[+shift][+alt]+key`，key 恒小写；`F5` → `f5`。
- 键词汇表显式列举（a..z、0..9、f1..f12、escape/enter/tab/space/backspace/delete/insert/home/end/
  page_up/page_down/arrow_*）。空串、空 token、未知键、重复修饰键、多键一律拒绝。

### 内置默认表（10 条）

| chord | command id | 编辑器层动作（待接线） |
|---|---|---|
| `ctrl+k` | `command_palette` | 打开命令面板 / 聚焦搜索 |
| `ctrl+shift+b` | `build_pack` | 打包（本模块已接线至 `build_panel.collect/build`） |
| `ctrl+s` | `save` | 保存场景 |
| `ctrl+z` | `undo` | 撤销 |
| `ctrl+shift+z` | `redo` | 重做 |
| `f5` | `play_toggle` | 播放切换 |
| `delete` | `delete_selected` | 删除选中 |
| `w` | `gizmo_translate` | gizmo 平移 |
| `e` | `gizmo_rotate` | gizmo 旋转 |
| `r` | `gizmo_scale` | gizmo 缩放 |

`w/e/r/delete` 的键 token 与 `editor.editor_key(st, key)` 现有分支一致；其余 id 需编辑器层补 if/else。

### 覆盖规则与冲突

- `custom` 覆盖 `builtin`：允许，**原地替换**（顺序不变），`builtin_count-1`、`custom_count+1`。
- `builtin` 覆盖 `custom`：拒绝（custom 永远优先）。
- 同 source 重复 chord：拒绝。
- 所有被拒绝的重复注册把 `conflicts` +1；非法 chord / 空 id / 非法 source 不计数，直接返回错误串。
- `stats`：`total`（当前生效绑定数）/ `builtin` / `custom` / `conflicts`（累计拒绝次数）。

### 序列化

确定性文本子集：`BE-SHORTCUTS-1;chord|id|source;...`，按 registry 插入顺序。
`deserialize` 校验头部、逐条 parse + register；冲突/非法记录不绑定（非法记录计入 conflicts）。
`serialize(deserialize(serialize(r))) == serialize(r)`（已测）。

### dispatch

- resolve 不到 → `{handled=false, command_id="none", error="", detail=""}`。
- 其余命令 → `{handled=true, command_id=<id>, error="", detail=""}`；实际 UI 变更由编辑器层按 id 执行。
- `build_pack` → 调 `build_panel.collect/build`，把 `Json.Stringify` 结果放进 `detail`。
  `ctx.dry_run=true` 时强制 `platform="web"`，走 `planned=true` 路径，**不产出 artifact、不写文件**。

## 验证（本机，2026-12-11）

```powershell
$w = "C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
& $w check src\editor\shortcuts.wang
& $w test tests\shortcuts.test.wang -j 1 -v
& $w test tests\shortcuts.test.wang -j 1 --native -v
```

结果：

- `check`：`ok: 4 module(s), 81 function(s), 9 struct(s)`
- 解释器：`9 passed, 0 skipped, 0 failed, 9 total`
- native AOT：`9 passed, 0 failed, 0 unsupported, 1 file(s)`
- 数字证据：内置表 `total=10 builtin=10 custom=0 conflicts=0`；覆盖后 `total=10 builtin=9 custom=1 conflicts=1`；
  dry-run `planned=true artifact='' sha256_len=64`；往返 `roundtrip_bytes=274 bindings=10`；
  双跑 serialize / build detail 全等。

未跑全量套件（按任务约束只跑单文件）。

## 状态 / 边界

- `[implemented]` 解析、内置表、冲突/覆盖、序列化、dispatch + dry-run build_pack，解释器与 native 全绿。
- 未接线：本车道只读 `editor.wang` / `build_panel.wang` / `input\actions.wang` / `interface-lock.md`，
  没有把快捷键接到真实键盘事件循环；`command_palette/save/undo/redo/play_toggle` 等 id 需编辑器层补 if/else。
  这不是能力阻塞，是本车道文件所有权边界。
- 未做：持久化到用户配置文件的磁盘读写（本模块只提供确定性文本 serialize/deserialize）。