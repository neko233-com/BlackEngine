## Context
BlackEngine 负责基础能力和 Agent 工具。独立 Git 仓维护可选模块，业务示例只消费显式依赖。
## Goals / Non-Goals
优先交付手牌的输入、视觉、回放和 Prefab 工作流。按许可证开发同类能力，不复制第三方实现。
## Decisions
术语采用 GameObject、Transform、Component、Prefab、Canvas、RectTransform 和 EventSystem。跨仓按稳定标识交换数据。发布记录固定仓库、版本或提交、测试命令和未验证平台。按依赖顺序提交，回退时恢复上一组已验的引用。
## Risks / Trade-offs
离线测试、宿主渲染和 SDK 实连分别核验。未发布的依赖不能写成可安装版本。
