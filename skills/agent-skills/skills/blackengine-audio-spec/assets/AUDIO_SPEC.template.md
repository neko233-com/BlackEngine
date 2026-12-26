# AUDIO_SPEC · 音频规范大纲（模板）

> 复制到工程根目录为 `AUDIO_SPEC.md` 并填写。三张配置表：`data/audio/bgm.json`、`data/audio/voice.json`、`data/audio/sfx.json`（模板见本技能 `assets/audio.*.template.json`）。

## 1. 目标平台与宿主

- 目标平台：Windows / Android / iOS / Web / 小游戏（按项目实际勾选）
- 宿主音频能力与边界：（是否支持 mp3 解码、混音/总线、语音；见 `blackengine-audio`）
- 多路输入：48 kHz 单声道 PCM16（宿主采集/播放时）

## 2. 默认格式与品质

| 项 | 值 |
| --- | --- |
| 交付格式 | MP3（默认三类统一） |
| 采样率 / 码率 | BGM 44.1 kHz 192–320 kbps 立体声；SFX 44.1 kHz 128–192 kbps；人声 44.1 kHz 96–128 kbps 单声道 |
| 响度 / 峰值 | BGM -16 LUFS；人声 -18～-14 LUFS；SFX -16～-12 LUFS；峰值 ≤ -1 dBFS |
| 循环 | BGM 循环首尾无缝，注明 loop 点；SFX/人声默认不循环 |
| 时长 | SFX ≤ 3 s（例外备注）；BGM 60–180 s |

## 3. 命名与目录

| 前缀 | 目录 | 配置表 |
| --- | --- | --- |
| `bgm_` | `assets/audio/bgm/` | `data/audio/bgm.json` |
| `voice_` | `assets/audio/voice/` | `data/audio/voice.json` |
| `sfx_` | `assets/audio/sfx/` | `data/audio/sfx.json` |

规则：`前缀 + {业务模块} + _ + {uid}`，小写字母数字，uid 不复用；文件主体 = id + `.mp3`。

## 4. Demo 占位策略

- 默认 `placeholder: true`、`status: "todo"`；**禁止电子合成音/程序 beep/假语音代替真实音频**。
- 代码只按配置表 id 调用；占位条目解析为静音/跳过并记录请求。
- 换真实音频只改文件 + 配置表（`placeholder:false`、`status:"done"`），不改代码。

## 5. 外包与验收

- 外包清单：`AUDIO_OUTSOURCING.md`（`[ ]` → `[x]`；`[x]` 仅备注为完成，不等于引擎验收）。
- 每条必须备注 `usage`（使用画面）与 `venue`（场地）及参考。
- 校验：`pwsh -NoProfile -File <skill>/scripts/check-audio-spec.ps1 -Project .`
- 实际播放/混音/真机验收另行记录。

## 6. 变更与例外

| 日期 | 变更（新前缀/超时长/覆盖默认） | 原因 | 审批 |
| --- | --- | --- | --- |
| | 初始版本 | | |
