# 本地断点实验

从 Skill 目录运行 [checkpoint.py](../scripts/checkpoint.py)。需要 Python 3.9+ 标准库及其 sqlite3 模块。选一个独立的、可写的临时目录放数据库，以下用相对路径演示。不要指向真实用户存档。每条命令启动一个新进程。

```sh
python scripts/checkpoint.py assets/lighthouse.json direct 1 q1 --db trial.sqlite --slot pilot
python scripts/checkpoint.py assets/lighthouse.json direct      --db trial.sqlite --slot pilot
python scripts/checkpoint.py assets/lighthouse.json direct 1 q1 --db trial.sqlite --slot pilot
python scripts/checkpoint.py assets/lighthouse.json direct 2 q2 --db trial.sqlite --slot pilot
```

| 操作 | 修订号 | 余油 | 已亮 | 本次通知 |
|---|---:|---:|---|---|
| 第一步 q1 | 1 | 1 | a | q1:0 |
| 无命令恢复 | 1 | 1 | a | 无 |
| 重传第一步 q1 | 1 | 1 | a | 无，duplicate 为 true |
| 第二步 q2 | 2 | 0 | a、b | q2:0 |

只读进度时省略步号和命令 ID。首次打开会初始化数据库与表，缺档返回修订号 0，不提交进度。换一个新槽位可从头运行。槽位和命令 ID 使用小写字母开头的字母、数字和下划线。编号从 1 开始，对应 [示例配置](../assets/lighthouse.json) 里所选路线的步骤。重复请求返回当前快照，旧事件不会再播放。临时库保留在指定路径。

## 从执行顺序看边界

1. [规则工具](../scripts/game_config.py) 负责校验和推演。规则算法版本、资源表、事件表、技能表、初态与步骤一起算摘要，预期结果不参与。改变内容或算法后使用新槽，原槽拒绝混用。摘要只用于判定兼容性。更改语义时更新 RULESET。
2. [存储和通知](../scripts/local_runtime.py) 不认识航标和油。Slots 接口提供带修订号的读取和条件提交。专用 SQLite 连接用单条条件写入提交整个日志。第一版存档的 ids 在内存中迁移成有序命令，下一次有效提交才升级为第二版。未知版本、损坏或冲突不写回。
3. 资源和已亮集合由初态与已提交命令确定，重开按顺序恢复。只在新命令成功落盘后发布本次事件。消费者按注册顺序调用，退订后失效，表现失败见 observer_errors。回调不能在同一作用域内同步发起下一次提交。新意图交给下一次调度。命令冲突、配置不兼容、存储错误和规则拒绝以退出码 2 报告。写入冲突先重读，再决定是否原 ID 重试。

## 迁移练习

- 新槽选择 shortage，先后执行两步。第二步因余量不足退出，重开仍保持第一步。改用 detour 先补给，不会产生虚假的亮灯事件。
- 在配置副本里将资源、技能和事件 ID 分别完整替换为 crystal、open_gate、gate_opened，成本改成 2。新槽首步后水晶归零，下一步失败。按新设计更新预期后另用配表工具验证。无需增加按名称分支的代码。
- 这是短路线的确定性命令日志，每次调用推演到完整动作结束，适合对照存储与事件语义。长局需快照、日志截断和去重窗口。这里未实现引擎中途 Tick 续战、备份轮换、跨设备同步或可靠消息队列。提交后进程终止可能丢失表现通知，重要业务结果必须从存档恢复。详见 [存档策略](persistence.md) 与 [事件生命周期](events.md)。
