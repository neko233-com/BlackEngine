## Why
早期卡牌演示把低分辨率、斜视镜头和程序化图案放在同一帧，无法判断哪个因素影响可读性。
## What Changes
提供同图集、同光照和同布局的离屏对照，记录覆盖像素、采样差异和 PNG。
## Capabilities
### New Capabilities
- `card-render-comparison` 用固定输入比较卡牌画面。
## Impact
仅 examples/card-lighting 和文档。无引擎运行时依赖变化。
