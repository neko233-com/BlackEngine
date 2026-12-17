# 面板设计器的草稿模型

[panel_draft.wang](../src/panel_draft.wang) 管理一份内存草稿，使用[项目数据面板](panel-manifest.md)里的 BEPANEL1 格式。所有编辑都交给运行时使用的 [panel_manifest.wang](../src/panel_manifest.wang) 验证。模型没有 GUI、文件系统、脚本执行或剪贴板依赖。

## 从编辑到保存

下面的例子在已有说明下方加入错误计数，再把计数拖到第一行。导入路径相对于 `editor/tests/`。

```wang
import "../src/panel_draft.wang" as draft;
@version("1")

fn main(){
    let source="BEPANEL1\npanel\tstatus\tStatus\t状态\nlabel\ttip\tReady\t就绪";
    let d=draft.open(source,0);
    Assert(d.book.ok);
    Assert(draft.insert(d,"metric"));
    Assert(draft.update(d,"Errors","错误数","errors"));
    Assert(draft.move(d,0));
    Assert(draft.dirty(d));
    AssertEq(d.book.panels.Get(d.page).items.Get(0).value,"errors");
    Assert(draft.undo(d));
    AssertEq(d.selected,1);
    Assert(draft.redo(d));
    Io.Println(d.text);
}
```

宿主负责检测外部修改，并把 `d.text` 原子写入项目的 `Editor/panels.beui`。写入成功后调用 `draft.saved(d)` 推进保存基线。取消、写入失败或检测到冲突时保留草稿和原基线。已经保存的修改仍能撤销。

## 状态与命令

- `open(text,page)` 从原文读取，页号和行号都从零开始。有效文档默认选中指定页的第一行，页号越界时回到首页。无效文档保留输入文本，`book.ok` 为假，`page` 与 `selected` 均为 -1，错误保存在 `error`。没有项目文件时可以向 `open` 传入 `encode(view.book)` 得到的内置面板清单。
- `book`、`page`、`selected` 提供当前文档和选择，供界面读取。请通过命令修改草稿。每次编辑成功后重新从 `d.book` 获取当前面板和子项。先前持有的对象仍描述旧内容。
- `select(d,page,index)` 只改变选择。`move(d,index)` 移动选中项，参数是移动完成后的页内下标。若拖放界面提供的是插入缝隙下标，向后移动时先减一。
- `insert(d,kind)` 在选中项后插入并选中新项。可用类型为 `section`、`label`、`metric`、`button`、`divider`。新指标默认显示 `selected`，新按钮默认打开 `Console`。`duplicate(d)` 复制双语文案和绑定，保留独立 ID。
- `update(d,en,zh,value)` 一次提交完整表单。指标的 `value` 为绑定名，按钮为操作名或 `panel:目标ID`。说明和分节的 `value` 必须为空。分隔线的三个字段都必须为空。字段中不允许 Tab、回车或换行，其他字符、长度和操作白名单均按清单规则检查。
- `remove(d)` 删除当前项，优先选中后一项，否则选中前一项。每页必须保留至少一项。
- `title(d,en,zh)` 只修改当前页的双语标题，页面 ID 与已有跳转保持稳定。`add_page(d)` 在末尾添加含一条说明的新页并切换过去。`remove_page(d)` 会拒绝删除唯一页面，或者删除其他保留页面仍在引用的页面。可以先修改跳转按钮再删除目标页。
- `audio_page(d)` 创建音频快照页，用 `mix_` 和 `audio_` 前缀分配 ID。全页作为一次编辑提交，若超过文件或页面限制则保留原文。
- 页和子项共享 ID 空间。新 ID 使用声明类型和最小可用正整数，如 `metric_1`。排序、修改文案、撤销和重做都不会重命名既有 ID。

编辑命令成功时返回 `true`。返回 `false` 且 `d.error` 非空表示输入或目标无效。原地拖放、重复提交同样的文案或没有可撤销的步骤会返回 `false` 且错误为空。失败和无变化均不新增撤销记录，也不清空重做记录。

## 历史与文本

`undo(d)` 和 `redo(d)` 会同时恢复原文、页码与选中行。`can_undo(d)` 和 `can_redo(d)` 可直接用于按钮启用状态。撤销与重做合计最多 64 步，每一步最多保留一份 65536 字节的合法清单和两个下标。撤销后成功提交新编辑时会丢弃原来的重做分支。

`dirty(d)` 逐字比较当前 `text` 与 `original`。打开和历史恢复保留原始字节。编辑时保留统一的 CRLF 或 LF 换行，以及末行是否带换行。混用换行符的文档在首次实际修改时统一成 LF。独立的 `encode(book)` 输出 LF 且末行不附加换行，非法对象返回空串。

[模型测试](../tests/panel_draft.test.wang) 覆盖双语编辑、双向排序、身份稳定、跨页引用、错误回滚、历史上限与保存后撤销。可在仓库根目录运行以下受管测试。

```powershell
. ./scripts/guard.ps1
$wang = Get-Wang
Push-Location editor
try {
    Invoke-BeProcess $wang @('test','tests/panel_draft.test.wang','-j','1') 90
    Invoke-BeProcess $wang @('test','tests/panel_draft.test.wang','-j','1','--native') 90
} finally {
    Pop-Location
}
```
