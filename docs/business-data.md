# 业务组件引用与配置热重载

两个模块都需要业务代码显式导入。默认关闭引用解析和配置热更，均不创建线程、文件监听器或全局单例。

## 用可选组件查找相机

```wang
import "../src/core/component.wang" as core;
import "../src/business/auto_reference.wang" as refs;
@version("1")

fn connect(reg:core.ComponentRegistry) -> refs.AutoReferenceComponent {
    let a=refs.auto_reference(4);
    refs.bind(a,"main",9,"camera",true);
    refs.bind_self(a,"local","camera",false);
    core.reg_attach(reg,a);
    a.set_enabled(true);
    return a;
}
```

上例中实体 4 要求实体 9 拥有相机，也可以引用自己的相机。每个组件最多声明 128 个绑定，别名和组件类型可包含 1 至 64 个 ASCII 字母、数字、下划线、点或短横线。实体编号非负，别名不能重复，不允许引用 `auto_reference` 自身。可用 `refs.unbind(a,"local")` 移除绑定。

`refs.ready(a,reg)` 检查自身已启用且所有必需目标存在。可选目标缺失不会阻止就绪。目标自身的启用状态由业务代码检查。`refs.resolve(a,reg,"main")` 每次使用实体编号和组件类型查询注册表，因此目标替换、卸载或重新挂载后无需重建绑定。未启用、未知别名或缺少目标时返回 `NullComponent`，其 `kind()` 为空字符串。组件仅保存绑定描述，避免与注册表形成所有权环。

`a.to_data()` 可随 `core.reg_snapshot` 保存。`refs.restore(a,line)` 仅在整行校验通过且实体编号匹配后覆盖原绑定和开关。

## Excel 离线导出约定

每张表导出成一个无 BOM 的 UTF-8 JSON 数组。表名和单调递增的非负修订号由宿主传入。工作表名可映射为表名，首行用作字段名。将 ID 列设为文本以保留前导零。运行时直接读取导出结果，不启动 Excel。

```json
[
  {"id":"01","label":"铁剑","cost":12.5,"trade":true},
  {"id":"02","label":"布衣","cost":4,"trade":false}
]
```

- 表名和字段名使用至多 64 个字符的 ASCII 标识符，以字母或下划线开头，后续可含数字。每行必须有非空字符串 `id`，长度至多 128，区分大小写，不允许首尾空白或重复。
- 每列只含同一类型的字符串、有限数字或布尔值。不接受空表、缺列、重名列、嵌套结构、空值或热更新中的列类型变化。列顺序可以变化。字符串支持 JSON 转义和 Unicode 代理对，禁止 NUL。
- 数据库最多 128 张表。每表最多 4 MiB、65536 行、128 列。单个字符串在文件中至多 4096 字节，数字词法单元至多 64 字节。

## 业务代码控制更新时机

```wang
import "../src/business/config_reload.wang" as cfg;
@version("1")

fn replace_items(db:cfg.Database, revision:int64, body:string) -> bool {
    if(!cfg.needs_reload(db,"Items",revision)){return false;}
    return cfg.reload(db,"Items",revision,body);
}
```

1. 用 `cfg.database()` 创建实例，调用 `cfg.load(db,"Items",1,body)` 注册初始表。重复注册失败。加载可以在热更关闭时完成。
2. 显式调用 `cfg.set_enabled(db,true)`。在帧边界或暂停状态用 `cfg.needs_reload` 比较修订，可在读取文件前跳过未变表。宿主负责获取内容，不要在模拟步内访问文件系统。
3. 对变更表传入完整的新数组。成功后仅替换这一张表，删除的行随之消失。相同修订和相同内容重复提交返回成功，跳过解析且不增加 `db.changes`。旧修订、同号冲突、格式或结构错误返回 `false`，原因见 `db.error`。失败后可修正数据并重试同一新修订。
4. 用 `cfg.count`、`cfg.contains`、`cfg.kind`、`cfg.revision` 查询表信息。缺失表的修订是 `-1`。`cfg.value(db,"Items","01","label","未知")` 返回字符串，数字保留原始文本。精确整数应读取原文。需要浮点或布尔时使用 `cfg.number` 或 `cfg.boolean`，最后一个参数是查找失败或类型不匹配时的回退值。
5. `let saved=cfg.snapshot(db);` 保存各表名称、修订和源文本。`cfg.restore(db,saved)` 在临时数据库中重新校验，全部成功才整体恢复，保留当前热更开关。该操作是显式回滚，允许恢复旧版本。业务层应通过查询接口访问数据，避免直接修改内部列表和映射。

## Excel 到运行时

使用独立私有 [wang-excel](https://github.com/neko233-com/wang-excel/tree/a89d81246a1cea6f197d45a691af2499cea978d3)。将受信任的检出放在 BlackEngine 的同级目录，或将 BLACKENGINE_EXCEL_HOME 指向它。导入命令离线编译工具，工作簿只作为数据。引擎和游戏运行时不需要下载 Excel 库。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 table ../wang-excel/tests/items.xlsx Items
```

首行列名为 ASCII 标识符，必须有 id，建议将 ID 列在 Excel 中设为文本。列类型保持一致。公式默认拒绝，重名列、重复 ID、坏表、文件损坏均不得发布。成功输出一行 `blackengine.table/1` JSON 和 `build/tables/<sha256>.json`，包含工作簿与结果的摘要、行数、字节数、解包时间、导出时间和运行时校验建索引时间。目录中已有内容不会被覆盖。这些生成物由开发者选择是否纳入工程资源。

宿主在收到新资源的通知后，将表名、本次修订、JSON 文本和期望的小写 SHA-256 传给 `cfg.refresh(db,"Items",rev,body,sha)`。首次发布建立索引，更新须先启用热更。修订由项目的可信发布流程分配，摘要用于核对数据完整性。失败检查 db.error，旧表保持在线。导入命令不会自动改写运行中的游戏状态。多人同步时由项目保证换表时刻一致。

一次 50,000 条记录、四列、3,302,798 字节 JSON 的合成表导入中，解压及工作表准备为 1029 ms，逐行导出 362 ms，引擎校验建索引 526 ms。计时不含编译及写盘。表格由 wang-excel 的 tools/fixture.ps1 生成，输出 SHA-256 为 `853011469dab8612be6b75c008d7fc042cbf63b9cf1e14cd3d4ac1bef63c43db`。真实数据的字符串长度和列数会改变性能。当表格较大时应当在载入阶段或适当的切换点执行校验和重建，不要在音频回调或模拟步中导入。

## 测试入口

```powershell
. ./scripts/guard.ps1
$wang = Get-Wang
foreach ($file in 'tests/auto_reference.test.wang','tests/config_reload.test.wang') {
    Invoke-BeProcess $wang @('test',$file,'-j','1') 90
    Invoke-BeProcess $wang @('test',$file,'-j','1','--native') 90
}
```
