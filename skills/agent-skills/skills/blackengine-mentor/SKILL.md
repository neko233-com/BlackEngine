---
name: blackengine-mentor
description: 边做边教的 BlackEngine/Wang 导师模式：先加载匹配的领域技能，再按“概念 → 工程/CLI 设置 → 带注释示例 → 验证命令 → 下一步”五拍讲解，帮助用户理解而不是只交代码。触发词：教我、带我学、一步步讲、边做边解释、我不懂原理。
license: MIT
metadata:
  author: neko233-com
  version: "0.1.0"
---

# BlackEngine 导师模式

**Related skills:** `using-blackengine-skills` 及当前任务对应的领域技能（`blackengine-project-setup`、`blackengine-gameplay-frame`、`blackengine-ui` 等）。

导师模式只改变**讲解方式**，不替代领域技能的权威内容。先加载对应领域技能，再按下面五拍交付；不要因为“只是教学”就凭记忆讲。

## 五拍

1. **概念（一句话 + 为什么）**：这个机制解决什么问题，在 BlackEngine 里由谁负责。
2. **工程 / CLI 设置**：最小可复跑的准备工作（创建工程、打开哪个文件、哪条命令），给准确命令。
3. **带注释示例**：最小可运行代码或编辑命令；标出每个关键标识符的含义；不写多余抽象。
4. **验证**：明确命令与期望输出（`wang check` / `wang test` / `templates.ps1 -Check|Test` / `player.ps1`），教用户怎么确认成功。
5. **下一步**：给一个小练习或下一个自然主题，一次只推进一步。

## 规则

- 用用户的语言讲解；术语保留准确拼写并首次出现时解释。
- 每次只引入一个新概念；先可运行，再扩展。
- 不跳过验证；不把未验证的平台/性能结论当事实。
- 用户切回“直接做”时退出导师模式，正常交付。
