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
- 可选独立 [bridge 子包](bridge/README.md)：Story233 Markdown 转剧本，以及转已有 `blackengine-dialog` 的 `Box`。

## 游戏工程可选依赖

```toml
[dependencies]
GameDialogueManager = { git_package = { origin = "https://github.com/neko233-com/BlackEngine", tag = "dialogue-manager-core-v0.1.0", subdir = "packages/BlackEngine-DialogueManager" } }
```

以上不可变 Git tag 指向同一已验证核心 Lib 入口；不要写入 `src/wang.toml`、模板或 Player 构建。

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
import GameDialogueManager;
@Version("1")

pub fn Example(scriptText: string) {
    const mgr = GameDialogueManager.New(scriptText);
    if (GameDialogueManager.LastError(mgr) != "") { return; }
    GameDialogueManager.SetLocale(mgr, "zh");
    GameDialogueManager.Start(mgr, "");
    GameDialogueManager.Step(mgr, 0.25);              // dt_seconds 打字机，无墙钟与随机数
    const shown: string = GameDialogueManager.VisibleText(mgr);
    const speaker: string = GameDialogueManager.SpeakerName(mgr, GameDialogueManager.CurrentLine(mgr).Speaker);
    GameDialogueManager.CompleteTyping(mgr);
    if (GameDialogueManager.CurrentChoicesCount(mgr) > 0) {
        GameDialogueManager.Choose(mgr, 0);
    } else {
        GameDialogueManager.Advance(mgr);
    }
    const events = GameDialogueManager.DrainEvents(mgr);
    const commands: List<string> = GameDialogueManager.DrainCommands(mgr);
    const save: string = GameDialogueManager.Snapshot(mgr);
    GameDialogueManager.Restore(mgr, save);
}
```

状态常量：`STATE_IDLE`、`STATE_TYPING`、`STATE_WAIT`、`STATE_CHOICE`、`STATE_ENDED`。状态查询：`State`、`IsActive`、`IsTyping`、`IsWaiting`、`IsChoosing`、`IsEnded`、`LastError`。数据接口：`SetVar`、`GetVar`、`SetFlag`、`GetFlag`、`HasSeen`、`RecordSeen`、`EvalCondition`、`SetAuto`、`SetAutoDelay`、`SetSpeed`、`SetLocale`。剧本入口：`ParseScript`、`EncodeScript`、`Validate`、`LoadScript`。

可选独立桥接（`bridge/src/StoryBridge.wang`，不被 `Lib.wang` 导入）：`FromStoryMarkdown`、`StartStory`、`ToDialogBox`。

## 验证

当前严格的组合验证入口（需先安装桥接的准确依赖）：

```powershell
pwsh -NoProfile -File ./tools/test-dialogue-manager.ps1
```

历史 Wang1.0.11 之前 Headless 证据（macOS，`../wang/target/release/wang`）：4/4 自有文件严格所有权通过（自有违规 0；上游 `blackengine-story`、`blackengine-dialog` 184 项单独记录）；VM 15 通过 / 0 失败（`Lib.test.wang` 11，`StoryBridge.test.wang` 4）；native 15 通过 / 0 失败 / 0 不支持。

Wang Release `D8DD0DF14D20` 的增量复验中，快照恢复和已结束状态用例在 VM 与 native 均通过。独立游戏通过本地清单依赖导入本包，在 VM 和原生 AOT 得到一致的分支、事件顺序与单次命令。无效快照保留当前状态及原有命令队列。

## 当前 Wang1.0.11 纯核心源码验证

官方 Wang1.0.11 CWANG=0，Mac ARM64，strict100/1 无诊断，`Lib.test.wang` 原有11用例分别通过 Source/WBC/native。官方语义导入迁移仅将核心测试 `dm`→`DialogueManager`（173 个准确区间，检查164调用与172限定引用）；业务源码、原用例、字面量/注释和资源不变。实际凭证 `e23e9e4895ecc2990d363de343a70b634a32e0512f549bcc4ac7bd5932c5ec3a`。独立分支命名安装 Lib 实际通过 [run52852111779](https://github.com/neko233-com/BlackEngine/actions/runs/52852111779)，strict102/2 无诊断及代表性 Source marker，单个 v3 安装源锁05d7c2e9，凭证 `f2047ee0e99bb820c93ce39049cb603ed6e83eb83667eb16fd1ccbe8ff82c5f8`。[稳定 core-only 源码0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/dialogue-manager-core-v0.1.0) 指向同一已验证源码51db1381，不代表单独 tag 安装重复执行。原桥接与四个原用例的唯一当前源码迁移至独立 [bridge/](bridge/README.md)。仅改导入声明与限定别名的候选，在官方 Core/Story/Dialog/WangJson 准确锁定图中通过原4用例各 Source/WBC/native 与 strict212/4：[run52857372553](https://github.com/neko233-com/BlackEngine/actions/runs/52857372553)。独立分支命名安装实际通过 [run52858824871](https://github.com/neko233-com/BlackEngine/actions/runs/52858824871)（strict213/5 零诊断，代表 Source marker，5行v3锁5a16e272）；[StoryBridge0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/dialogue-story-bridge-v0.1.0) 指向同一已验源码 ed34179e，未重复执行 tag 安装；旧链接记录仍仅历史证据。不代表 GUI、渲染器或设备验收。

当前仅核心验证命令（包根目录）：`wang check . --ownership --json`；`wang test tests/Lib.test.wang --strict -j1 --result-json`，按需单独使用 `--wbc` 或 `--native`；桥接独立用例及锁见 [bridge/](bridge/README.md)。
