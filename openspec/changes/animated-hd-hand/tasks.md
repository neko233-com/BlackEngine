## 1. 原生手牌
- [x] 校验原画的八组名称、费用与战力，按稳定 ID 映射对方、手牌和场上状态
- [x] 统一 HD 与 4K 的内部渲染、窗口适配和指针坐标，验证合成输入及背缓冲回读
- [x] 以固定视觉时刻导出 72 帧出牌过程和八组各 24 帧的放大预览
- [x] 用 Wang 解码两档 PNG，逐张比较静止姿态下的动效像素并核对中路出牌
- [ ] 在 Windows、Linux、物理 4K 屏与真实键鼠下复验

## 2. 验收范围

[模板源码与复验命令](https://github.com/neko233-com/BlackEngine-template-CardBattle/tree/2c8350df535f5445fa69399bd26a35dc0acbf071/examples/HandWindow) · [卡内光效探针](../card-enchant-effects/tasks.md) · [帧缓冲探针](../card-gpu-capture/tasks.md)

在模板仓库根目录运行 HandWindow 的 hd、4k、smoke、smoke4k、motion、gallery 及 tests/TableProbe.wang。实测 macOS Apple M4。两档合成输入均恢复取消前画面，出牌后能量为 1。八个放大区域各有 25,173 至 54,227 个像素的 RGB 绝对差之和超过 24。窗口与源画分辨率独立记账。锁定依赖仍有 9 项所有权诊断。
