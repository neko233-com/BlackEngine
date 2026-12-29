# 世界画布的多指针输入

[WorldInput.wang](../src/ui/WorldInput.wang) 为每个窗口保存独立的按下记录。它通过 [world.pick](world-canvas.md) 读取通过深度测试和透明裁剪的像素。鼠标、触笔和多点触控都可使用相同接口，宿主负责分配互不冲突的非负 int64 指针 ID。

## 接入窗口

在 `src/tools/` 下引入 `../ui/WorldInput.wang` 为 `input`、`../ui/Event.wang` 为 `event`。下面假设已将 800×450 的 `world.Frame` 命名为 `f`。窗口客户区为 1280×800，居中显示为 1280×720，上下各 40 像素黑边。

```wang
// 初始化时创建，保留到窗口关闭。
const r=input.router(f,8);
Assert(input.viewport(r,1280,800,0,40,1280,720));

// 完成本帧所有世界画布的绘制后，按收到的先后顺序处理输入。
const a=input.route(r,42,event.pointer_new(408,520,true,true,false));
const b=input.route(r,9001,event.pointer_new(409,521,true,true,false));
input.cancel(r,9001);
const release=input.route(r,42,event.pointer_new(408,520,false,false,true));
if release.kind=="click" {
    Io.Println(ToString(release.surface)+" / "+ToString(release.target_id));
}
```

`router(f,capacity)` 一次预分配 1 至 64 个按下记录，传入无效容量会触发 `Panic`。每个窗口复用一个路由器。使用中的记录连续存放，查找次数不超过容量，按指针释放时只需移动尾部一条记录。悬停和按下空白处都不占用名额。调用方串行递交输入，多个指针可以同时保持按下。每次命中沿用现有的小型 `world.Hit` 结果，不复制帧缓冲或创建按 ID 大小增长的数组。

## 事件和取消

- `route(r,pointerId,pointer)` 返回 `world.Hit`。坐标 `x,y` 是画布局部像素。`surface` 是稳定表面 ID，`target_id` 是该表面的控件 ID。能看见表面但没有可交互控件时，表面和坐标仍有效，控件 ID 为 −1。
- `event.pointer_new(x,y,down,pressed,released)` 的后两项表示输入边沿。悬停返回 `hover`，按下按钮返回 `press`，同一指针在原表面原控件上移动和释放分别返回 `drag` 与 `click`。移动到别处时返回 `none`，回到原控件后仍可释放。任何位置的释放都结束该指针的按下记录，包括黑边、遮挡区和窗口外。
- 负 ID、互相矛盾的按下与释放边沿、无效画面、无效窗口或容量耗尽时返回 `none`，错误说明在 `r.error`。未命中也会返回 `none`，此时没有错误。新按下替换同一指针的上一次记录。容量耗尽不会挤掉其他指针。
- `active(r)` 返回当前有效按下数。`cancel(r,id)` 取消一个指针，返回是否存在记录。操作系统报告触摸中断时调用它。窗口失焦、关闭或移除交互对象时调用 `cancel_all(r)`。同一物理指针应只交给一套路由器处理，避免重复触发业务事件。
- 正常 `world.begin` 或 `world.begin_ortho` 允许跨帧释放。画面失效、`world.retarget` 更换目标、`world.cancel(f)` 都会变更帧的 `epoch`。路由器在下一次查询或输入时使旧按下记录失效，即使期间没有收到输入事件。更换整个 Frame 对象时调用 `bind(r,newFrame)`，它清空记录并恢复 1:1 映射。对象销毁后重用相同表面 ID 和控件 ID 前应主动取消，路由器无法从两个相同 ID 推断对象身份。

## 映射窗口坐标

默认将客户区像素直接作为渲染目标像素。使用 `viewport(r,windowW,windowH,x,y,w,h)` 指定窗口物理像素尺寸和实际显示矩形。窗口与矩形宽高均为正数且不超过 2147483647。左上角可以为负，最小 −2147483648。矩形必须与客户区相交。坐标须与窗口尺寸采用相同的像素单位，高 DPI 宿主应先完成逻辑坐标换算。

先按窗口和显示矩形的交集裁剪，再用未裁剪的显示矩形计算像素中心。令 `u=pointer.x-x`，则横向目标像素为 `floor((2*u+1)*targetW/(2*w))`，纵向同理。左上边界在内，右下边界在外。黑边上的输入不会被夹到最近的按钮。

重复提交相同的窗口配置不会影响正在进行的操作。任一尺寸或偏移变化都会清空按下记录。非法配置会禁用输入，直到重新配置有效矩形或绑定新的 Frame。调用 `world.retarget` 后，默认映射随目标大小变化，显式配置的矩形则保持原尺寸并按新目标重新换算。

## 无窗口验证

在仓库根目录用 PowerShell 7.7+ 执行[测试](../tests/WorldInput.test.wang)。用例使用实际微型 CPU 画布和合成指针事件，覆盖同时按下、乱序释放、容量、取消、帧失效、跨表面、黑边、负偏移及缩放。硬件触摸事件采集由宿主提供。

```powershell
#requires -Version 7.7
$ErrorActionPreference = 'Stop'
. ./scripts/guard.ps1
$wang = Get-Wang
Invoke-BeProcess $wang @('test','tests/WorldInput.test.wang','--strict') 120
Invoke-BeProcess $wang @('test','tests/WorldInput.test.wang','--strict','--native') 120
```
