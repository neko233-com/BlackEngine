# BlackEngine-DialogueManager

[English](README.md) | **中文**

BlackEngine 可选对话表现与剧情分支框架，纯 Wang、零依赖、确定性固定步长状态机。仅在需要对话管理的游戏工程中引入，不进入引擎核心、默认模板或 Player 构建。

`src/Lib.wang` **无任何 git/path 依赖**，也不被引擎核心导入。

## 特性

- `blackengine.dialogue/1` JSON 剧本格式，规范顺序编码与完整校验。
- 确定性打字机 `Step(mgr, dt_seconds)`、自动推进延迟、跳过与分支选择，不读墙钟与随机源。
- 变量、标记、已读行、条件表达式（`flag:key`、`!flag:key`、`var:key=value`、`seen:line`、`trust>=5`、`&&`、`||`）。
- 基于 `vars` 的本地化说话人别名（`speaker.<key>` 的 `en=...|zh=...` 或 `speaker.<key>.<locale>`）。
- 类型化事件队列（`line_start`、`typing_complete`、`choice`、`action`、`end`）与动作命令队列。
- JSON `Snapshot` / `Restore` 存档对接。
- 可选 `src/StoryBridge.wang`：Story233 Markdown 转剧本，以及转已有 `blackengine-dialog` 的 `Box`。

## 游戏工程可选依赖

```toml
[dependencies]
dm = { path = "../../packages/BlackEngine-DialogueManager" }
```

使用已发布标签时改用 Git tag 依赖；不要写入 `src/wang.toml`、模板或 Player 构建。

## 剧本格式（`blackengine.dialogue/1`）

```json
{
  "format": "blackengine.dialogue/1",
  "id": "intro",
  "start": "l1",
  "vars": {
    "trust": "0",
    "speaker.nek": "en=Neko|zh=猫"
  },
  "lines": [
    {
      "id": "l1",
      "speaker": "nek",
      "text": "你好，旅人",
      "portrait": "nek_smile",
      "emotion": "happy",
      "voice": "v_intro",
      "next": "l2",
      "speed": 30,
      "choices": []
    },
    {
      "id": "l2",
      "speaker": "nek",
      "text": "选择一条路",
      "choices": [
        {
          "text": "拿走钥匙",
          "next": "l3",
          "condition": "trust>=5 && !flag:locked",
          "record": "r_key",
          "action": "give:key"
        }
      ]
    },
    { "id": "l3", "speaker": "nek", "text": "欢迎", "choices": [] }
  ]
}
```

校验规则：固定 `format`、`id`/`start` 非空、行 id 唯一、行文本与选项文本非空、`next` 与选项 `next` 指向存在行、每行 0..8 个选项。`EncodeScript` 输出 `vars` 键排序后的规范 JSON。

## API 概览

```wang
import dm;
@Version("1")

pub fn Example(scriptText: string) {
    const mgr = dm.New(scriptText);
    if (dm.LastError(mgr) != "") { return; }
    dm.SetLocale(mgr, "zh");
    dm.Start(mgr, "");
    dm.Step(mgr, 0.25);              // dt_seconds 打字机，无墙钟与随机数
    const shown: string = dm.VisibleText(mgr);
    const speaker: string = dm.SpeakerName(mgr, dm.CurrentLine(mgr).Speaker);
    dm.CompleteTyping(mgr);
    if (dm.CurrentChoicesCount(mgr) > 0) {
        dm.Choose(mgr, 0);
    } else {
        dm.Advance(mgr);
    }
    const events = dm.DrainEvents(mgr);
    const commands: List<string> = dm.DrainCommands(mgr);
    const save: string = dm.Snapshot(mgr);
    dm.Restore(mgr, save);
}
```

状态常量：`STATE_IDLE`、`STATE_TYPING`、`STATE_WAIT`、`STATE_CHOICE`、`STATE_ENDED`。状态查询：`State`、`IsActive`、`IsTyping`、`IsWaiting`、`IsChoosing`、`IsEnded`、`LastError`。数据接口：`SetVar`、`GetVar`、`SetFlag`、`GetFlag`、`HasSeen`、`RecordSeen`、`EvalCondition`、`SetAuto`、`SetAutoDelay`、`SetSpeed`、`SetLocale`。剧本入口：`ParseScript`、`EncodeScript`、`Validate`、`LoadScript`。

可选桥接（`src/StoryBridge.wang`，不被 `Lib.wang` 导入）：`FromStoryMarkdown`、`StartStory`、`ToDialogBox`。

## 验证

在 BlackEngine 仓库根目录使用当前 Wang Release 编译器执行：

```powershell
pwsh -NoProfile -File ./tools/test-dialogue-manager.ps1
```

最新 Headless 证据（macOS，`../wang/target/release/wang`）：4/4 自有文件严格所有权通过（自有违规 0；上游 `blackengine-story`、`blackengine-dialog` 184 项单独记录）；VM 15 通过 / 0 失败（`Lib.test.wang` 11，`StoryBridge.test.wang` 4）；native 15 通过 / 0 失败 / 0 不支持。

Wang Release `D8DD0DF14D20` 的增量复验中，快照恢复和已结束状态用例在 VM 与 native 均通过。独立游戏通过本地清单依赖导入本包，在 VM 和原生 AOT 得到一致的分支、事件顺序与单次命令。无效快照保留当前状态及原有命令队列。
