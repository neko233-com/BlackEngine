# 可选的区域资源映射

同一份发布产物使用同一套资源。项目构建工具负责检查文件、目录、链接和哈希，并为选定的区域与渠道生成 `audit.tsv`。本包只解析调用方传入的清单，不扫描磁盘，也不依赖窗口或引擎模块。

## 接入

在消费项目的 `wang.toml` 中给本包配置依赖别名 `AssetAudit`。下面的函数接收已经读取的清单内容。普通工程使用 `AssetAudit.Create()` 创建的默认状态即可。

```wang
import AssetAudit;
@Version("1")

fn build_index(body:string)->AssetAudit.Index{
    const index=AssetAudit.Create();
    if(!AssetAudit.Read(index,"cn","shop",body)){
        Panic(index.error+" line "+ToString(index.line));
    }
    return index;
}
```

用 `AssetAudit.Path(index,"assets/img/foo.png")` 取得相对工程根的路径。完整键区分大小写，未配置的合法路径保持原样。已映射文件从本次暂存目录读取，未映射文件仍由原工程提供。解析失败时 `index.valid` 为假，先前映射和半成品都会被清除。此时任何路径查询均返回空串，调用方应终止本次构建。错误行号从 1 开始，0 表示整份清单或配置错误。

`AssetAudit.Variant(original)` 只计算候选文件名。必须在同一目录、最后一个扩展名前加一次 `_audit`，大小写和其余字符都保持原样。例如 `assets/sp/hero.skel.bytes` 对应 `assets/sp/hero.skel_audit.bytes`。原名已有该后缀、路径越界或扩展名无效时返回空串。

## 清单约定

UTF-8、无 BOM、LF 结尾。首行由 `BEAUDIT1`、区域和渠道组成，后续每行依次为原路径、替代路径，字段间使用一个 Tab。清单最多 16 MiB，允许 1 至 65,536 行映射。通过区域、首行和大小检查后，先检查 LF 行数；超出行数优先返回 `count`（65538 行），不构建部分映射，然后才检查每行内容。大小写折叠后重复的路径会导致整份清单失效。

区域与渠道分别匹配 `[a-z][a-z0-9_-]{0,31}`。路径以 `assets/` 开头，只用正斜线，包含后缀后最多 240 个 UTF-16 码元。不得使用 Win32 保留名、空组件、控制字符或尾随空格和点。扩展名为 1 到 12 个 ASCII 字母或数字。

## 验证

从 BlackEngine 根目录运行以下命令。第一个命令使用受管临时工程检查资源图、暂存清单和两种 Wang 后端对实际字节的读取。其余命令分别验证路径规则、索引冲突和容量边界。

```powershell
pwsh -NoProfile -File ./tools/test-asset-audit.ps1
. ./scripts/guard.ps1
$compiler=Get-Wang
foreach ($suite in 'Audit','Capacity') {
    $file="packages/asset-audit/tests/$suite.test.wang"
    Invoke-BeProcess $compiler @('test',$file) 240 -SlotWaitSeconds 30
    Invoke-BeProcess $compiler @('test',$file,'--native') 180 -SlotWaitSeconds 30
}
```

## 当前 Wang1.0.11 实测与独立包

[asset-audit-v0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/asset-audit-v0.1.0) 精确源码 f33d7c1bec2a04d68e0d17710687ce7c8df7cc11。原有 8 项各 Source/WBC/native 通过；原 65,537 行容量用例 Source 13.51 秒而 WBC 超时，新增早期行数检查后只重跑原容量及新增优先级用例，各后端 2/2 通过（原 Source 同用例 147 ms，单次测量，不是通用性能承诺）。[影响范围验证](https://github.com/neko233-com/BlackEngine/actions/runs/52818931883)。[独立安装](https://github.com/neko233-com/BlackEngine/actions/runs/52821560390)：真实 v3 锁 c753b83e，精确 branch source，strict 12 functions / 2 modules 及代表性 Source API 通过；随后同一源码建立不可变 tag，并非重复 tag 运行或 Full 资格。
