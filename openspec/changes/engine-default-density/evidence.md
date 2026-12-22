# 2× 默认值和发布验收

在 macOS Apple M4 验证。共享配置的 VM 和 native 各一项通过。单人模板不传画质时从引擎读取默认值，显式 1× 和 3× 保留。独立角色压测查看器同样使用引擎默认值，基准仍按实际背板像素。

- [软件入口](../../../docs/display-profile.md) 的 9 组计划断言通过。默认 2560×1440，开启后处理的横屏和竖屏估算均低于 320 MiB。DisplayProfile、Post 小用例各端合计 8 项通过。默认 PNG 未做新的视觉验收。
- 以发布前引擎提交 4656af9 为对照，软件入口完整依赖图仍有 145 处严格所有权诊断，分布在相同的 11 个文件。新密度模块和角色程序严格检查通过。该结果不代表所有软件渲染模块均已完成所有权迁移。
- 独立 [AnimGirl 源码](https://github.com/neko233-com/BlackEngine-template-AnimGirl) 与引擎并列放置。发布快照通过模板原生构建、单元测试和真实模型检查；[CharacterCrowd](../../../packages/skinned-mesh/tests/CharacterCrowd/README.md) 通过布局、远景、姿态图集检查和原生构建。两者使用 wang-gui v0.4.0，锁定 d5f037eefcd5cc2ed35bdf85750c167936e8bda3。未上传本地 AK-74M、贴图、截图或构建缓存。
- [ChronoArena](../../../examples/ChronoArena/Crowd.md) 发布入口已复验，240 个躯干区域可见，分组与逐人路径 RGB 差异为 0。引擎动画与时间线 VM/native 各 24 项通过。时间线采样输出缓冲迁移见[接口约定](../../../docs/interface-lock.md)。Windows 和 Linux 未实测。
