## 1. 手牌优先
- [x] 验证[八张动态手牌](../animated-hd-hand/tasks.md)与 [HD、4K 原生画布](../card-gpu-capture/tasks.md)，默认 HD，保留低分辨率回归入口
- [ ] 分层制作角色动作与前后景，验证大幅特写中主体动画、清晰度与遮挡
- [x] CardBattle 以稳定 ID 支持选牌、拖放、取消、出牌和重放，验证重叠与空手牌
- [x] 验证 macOS 原生窗口、指针捕获、合成输入和 GPU 回读，见 [窗口记录](../card-hand-window/tasks.md)
- [ ] 复验真实鼠标、触摸和键盘焦点，验收横竖屏与安全区
- [x] 通过 Agent CLI 生成可撤销的多物件 Prefab，验证保存后重新加载
## 2. 渲染与 UI
- [x] 主程序 demo 默认 HD，[分段渲染](../hd-display-profile/tasks.md)实测 HD 和 4K，像素尺寸通过显式参数选择
- [ ] 将独立 2D、3D 示例的画面设计与高分辨率输出分开验收，保留 HD、4K 原生截图与镜头配置
- [x] Demo2D 和 Demo3D 以当前 Wang 分别生成可复验的非黑 PNG
- [ ] 复用 Canvas、RectTransform、EventSystem 适配手牌、背包和商店的交互
- [ ] 验证桌面三宿主、手机和 Web 的实际输入与渲染，分开记录
## 3. 可选库
- [x] 独立 Wang Steam 客户端绑定验证缺库、生命周期、回调泵
- [ ] 验证具有授权的 Steam 账号实连与事件订阅
- [x] 用 Git 标签和锁组合 Tween、Camera2D、Input、Inventory，验证领牌与动画
- [ ] 验证四库独立增删，跟进锁定版本的严格所有权检查
- [ ] 以卡牌、平台跳跃、3D 动作和策略模拟验证存档、状态机、AI 导航、镜头、资源加载与回放
- [ ] 检查各独立仓的许可证、示例和 VM、native、AOT 结果后再标为正式支持
