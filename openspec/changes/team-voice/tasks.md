## 1. 实现

- [x] 1.1 新增 `../BlackEngine-TeamVoice/wang.toml` 与 `src/Const.wang`、`src/Frame.wang`、`src/Types.wang`、`src/Session.wang`、`src/Bridge.wang`、`src/Lib.wang`
- [x] 1.2 实现确定性状态机、稳定 ID 成员表、PTT/VOX、Q16 定点增益、固定 PCM 帧信封、有界抖动环 drop-oldest 与丢包/乱序统计
- [x] 1.3 实现显式未绑定宿主桥结果和Host描述符契约，暴露 `FEATURE_TEAMVOICE` 宏名

## 2. 验证

- [x] 2.1 所有 `.wang` 文件通过 `Get-Wang check --ownership`
- [x] 2.2 14 项 `@Test` 在 VM 与 `wang test --strict --native` 双端通过
- [x] 2.3 通过 `Invoke-BeBuildBin` 编译无窗口 harness，VM 与原生 AOT 输出逐字一致
- [x] 2.4 `openspec validate team-voice --strict --no-interactive` 通过

## 3. 未验证边界（宿主接入后另验）

- [ ] 3.1 真实麦克风/扬声器与三平台宿主音频桥（Windows/macOS/Linux、Android、iOS）
- [ ] 3.2 微信/抖音小游戏原生音频宿主接口与真机延迟/丢包听感
- [ ] 3.3 OPUS 编解码、网络传输、加密、回声消除与服务端混音
