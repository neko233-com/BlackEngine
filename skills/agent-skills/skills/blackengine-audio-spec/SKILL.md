---
name: blackengine-audio-spec
description: BlackEngine 音频资源规范与外包配置：bgm_（背景音乐）、voice_（人声）、sfx_（音效）三类前缀与命名，默认统一 mp3 兼容；3 类音频各对应 1 张配置表（data/audio/bgm.json、voice.json、sfx.json）；Demo 禁止用电子合成音/程序 beep 代替真实音频，必须用配置表 id 占位；每条备注使用画面与场地便于外包音频；完成后打勾 [x] 仅备注为完成。用于音频制作、占位、外包、加载与验收。
license: MIT
metadata:
  author: neko233-com
  version: "0.1.0"
---

# BlackEngine 音频规范（BGM / 人声 / 音效）

**Related skills:** `blackengine-audio`、`blackengine-save-data`、`blackengine-gameplay-libraries`、`game-creator`、`blackengine-testing`。

音频资产先有**配置表条目**，再有文件。代码只引用配置表 id；Demo 阶段用 id 占位，**不允许合成假音频**。

## 1. 三类与命名

| 前缀 | 类别 | 文件 / 目录 | 配置表 |
| --- | --- | --- | --- |
| `bgm_` | 背景音乐（BGM） | `assets/audio/bgm/bgm_{业务模块}_{uid}.mp3` | `data/audio/bgm.json` |
| `voice_` | 人声 / 对白 / 播报 | `assets/audio/voice/voice_{业务模块}_{uid}.mp3` | `data/audio/voice.json` |
| `sfx_` | 音效（UI/战斗/环境/技能等） | `assets/audio/sfx/sfx_{业务模块}_{uid}.mp3` | `data/audio/sfx.json` |

- `{业务模块}`、`{uid}`：小写 ASCII `[a-z0-9]+`，单段写进 id（`bgm_main_001`、`voice_lobby_001`、`sfx_ui_001`）。
- **uid 永久不变、不复用**；改内容/重录沿用同一 id 覆盖文件；需要新旧并存时分配新 uid 并更新大纲。
- 文件名主体 = 配置表 id + `.mp3`；全部小写，禁止中文、空格、括号、`最终版`、`final`、`v2`、日期后缀。
- 新前缀/新类别必须先写进工程 `AUDIO_SPEC.md` 大纲并评审，不得临时造 `sound_`、`music_` 等。

### 默认格式与品质基线（项目可在大纲覆盖）

| 项 | 默认 | 说明 |
| --- | --- | --- |
| 容器/编码 | **MP3**（MPEG-1 Layer III，`.mp3`） | 三类默认都用 mp3，兼容各平台与工具链；不交付 WAV/OGG/FLAC 作为默认正式资源 |
| 采样率 | 44.1 kHz（48 kHz 可用） | 引擎多路 PCM 输入为 48 kHz 单声道 PCM16；交付前按目标宿主/大纲确认 |
| 码率 | BGM 192–320 kbps 立体声；SFX 128–192 kbps；人声 96–128 kbps 单声道（或按大纲） | 避免削波与过度压缩 |
| 响度 | BGM 约 -16 LUFS；人声约 -18～-14 LUFS；SFX 约 -16～-12 LUFS；峰值 ≤ -1 dBFS | 同项目保持一致，在大纲写明 |
| 循环 | BGM 标记循环时首尾无缝（loop 点单独备注） | 非循环曲目写 `loop:false` 与自然收尾 |
| 时长 | SFX 典型 ≤ 3 秒；人声单句按台词；BGM 60–180 秒 | 超出行情在大纲/条目备注原因 |
| 语言 | `voice_` 标注语言（`language` 字段）与说话人；至少覆盖项目承诺语言 | 文本走 i18n，不写死在代码 |

## 2. 三张配置表（3 类 → 3 表）

工程默认路径 `data/audio/bgm.json`、`data/audio/voice.json`、`data/audio/sfx.json`，模板见 `assets/audio.*.template.json`。

```json
{
  "format": "blackengine.audio.bgm/1",
  "kind": "bgm",
  "prefix": "bgm_",
  "dir": "assets/audio/bgm",
  "formatFile": "mp3",
  "items": [
    {
      "id": "bgm_main_001",
      "title": "主城主题",
      "file": "assets/audio/bgm/bgm_main_001.mp3",
      "usage": "主界面/主城大厅待机循环",
      "venue": "主城广场（黄昏，钟声与远处人声）",
      "loop": true,
      "placeholder": true,
      "status": "todo",
      "durationSec": 90,
      "bpm": 96,
      "loudnessLufs": -16,
      "reference": "温暖弦乐 + 轻打击（参考待填）",
      "note": "占位：demo 静音，不使用合成音"
    }
  ]
}
```

- `format`：`blackengine.audio.bgm/1` / `blackengine.audio.voice/1` / `blackengine.audio.sfx/1`；`kind` 与 `prefix`、表文件一一对应。
- 必填：`id`、`title`、`file`、`usage`（**使用画面**）、`venue`（**场地**）、`loop`、`placeholder`、`status`（`todo` | `done`）。
- 建议：`durationSec`、`bpm`（BGM）、`loudnessLufs`、`reference`（风格/参考）、`language`/`speaker`（voice）、`note`。
- **每一条**必须有 `usage` 与 `venue`，写到外包音频专业人士可以直接理解：用在哪个画面/界面/剧情节点，发生在什么场地/环境，情绪与节奏要求。只写“游戏音效”不合格。
- 代码只引用配置表 id（如 `PlaySfx("sfx_ui_001")`、`SwitchBgm("bgm_main_001")`）；不写裸文件路径、不按文件是否存在分支。

## 3. Demo 占位硬规则

- **制作游戏 Demo 时，不使用电子合成音/程序生成 beep、振荡器、白噪声、临时合成旋律或假语音代替实际音频。**
- Demo 默认所有条目 `placeholder: true`、`status: "todo"`，文件可暂缺；代码保留按 id 调用的真实路径，加载层遇到占位条目解析为**静音/跳过**（并可记录播放请求事件 id、tick、结果用于验证）。
- 缺失 id（表里没有）必须显式报错或记录未找到，**不要回退到合成音频**。
- 不可塞入来源不明的免费音效或占位假音冒充交付；如项目已有真实音频，直接引用对应 id 并 `placeholder: false`。
- 换真实音频只改文件 + 配置表（`placeholder: false`、`status: "done"`），**不改玩法代码**。用测试验证：占位时静音且请求按 id 记录；替换后同一 id 输出真实音频。

## 4. 外包清单与打勾

模板：`assets/AUDIO_OUTSOURCING.template.md`；建议导出到工程根 `AUDIO_OUTSOURCING.md`。

- 每条一行，列：完成 `[ ]`、类别、id、使用画面、场地、时长/BPM/循环、风格参考、交付文件、备注。
- 完成后把 `[ ]` 改成 `[x]`，并同步配置表 `status: "done"`、`placeholder: false`。
- **`[x]` 只是备注为完成**（负责人/外包交付备注），**不等于引擎验收通过**。仍需：文件存在且为 mp3、时长/响度/循环正确、配置表加载、目标宿主实际播放与混音验收；未验证项如实写“未验证”。

## 5. 大纲维护与校验

- 工程根 `AUDIO_SPEC.md`（模板 `assets/AUDIO_SPEC.template.md`）维护：目标平台、格式/采样率/码率、响度、循环与时长约定、三张表路径、占位策略、新前缀审批、变更记录。**新类别/新尺寸或覆盖默认值必须先改大纲**。
- 随技能校验器（pwsh 7）：

```powershell
pwsh -NoProfile -File <skill>/scripts/check-audio-spec.ps1 -Project <project>
```

检查：三张表存在且 schema/kind/prefix 对应；id 符合 `prefix + 模块 + uid`；三表 id 不重复；`usage`/`venue`/`placeholder`/`status` 必填；`file` 位于对应目录且为 `.mp3` 且文件名 = id；`placeholder:false` 时文件必须存在且具 MP3 头（`ID3` 或帧同步 `0xFFEx`）；`status=done` 与 `placeholder=true` 冲突给出警告。退出码 1 表示有错误。

## 6. 接入 BlackEngine

- 音频运行时/混音/限幅/多路 PCM 输入见 `blackengine-audio`；资源包与签名更新见 `blackengine-save-data` / `blackengine-platform-export`。
- 音频文件与配置表进入热更资源组前先通过校验器与目标宿主播放验收；不要将未授权/无版权音频写进仓库或发行包。
