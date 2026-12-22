## Why
两个模板的默认回放只有 160×90 和 96×72。要定位构图、素材与输出尺寸各自的限制，需要在相同玩法状态和相机下观察实际 HD 与 4K 像素。

## What Changes
新增离线 Wang 取景入口，读取仓内固定版本的两个模板，导出 PNG 和镜头记录。保留模板默认回放及完整性校验。

## Capabilities
### New Capabilities
- `demo-scene-capture` 固定场景的双分辨率取景。

## Impact
只涉及 examples/SceneProof 和验收记录。无需变更独立仓、Player、GUI 或引擎接口。
