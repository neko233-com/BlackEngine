# BlackEngine-template-CardBattle

自包含纯 Wang 3D 卡牌战斗模板：三路战场、透视相机、带真实厚度的定向卡牌薄盒、翻牌中段扫动、多风格程序化卡面/卡背、卡包包装、逐卡边框氛围特效、稀有度边框、全息镭射、费用/战力圆珠与数字点阵、圆角裁切、发光战线与地面软阴影，以及蛛丝捆绑、单路/全局打出特效、3D 牌面交互姿态、3D 抽卡与开卡包动画。无 GPU、无 FFI，渲染器内部不碰文件系统，只读取文本场景并用 stored DEFLATE 输出 PNG。

## 卡面风格

每张牌用 `style` 选择正反面风格（共 6 种）：

| style | 名称 | 正面 | 背面 |
| --- | --- | --- | --- |
| 0 | `cosmic` | 能量射线、菱形徽记、星点、全息条带 | 星盘同心环 + 四芒星徽记 |
| 1 | `anime` | 粉彩天空 + 赛璐璐二次元头像（头发/大眼/腮红）、缎带铭牌 | 粉彩波纹 + 大爱心 + 星点 |
| 2 | `spider` | 红蓝蛛丝战衣、黑色蛛网面罩、白色斜切大眼、漫画网点半调背景、黑底红蓝铭牌 | 红底放射蛛网 + 白色蜘蛛徽记 + 蓝钻纹带 + 白色角星 |
| 3 | `gilded` | 象牙金雕花边框、拱形画窗、手绘日月徽章、卷轴铭牌 | 金色星盘环 + 日月徽记 + 罗盘星 |
| 4 | `pixel` | 复古像素头像/像素风景、粗像素边框、方块铭牌 | 像素纹章 / 像素网格卡背 |
| 5 | `booster` | 卡包正包装（斜纹、星徽、标签） | 卡包背包装（标签 + 条码纹） |

默认场景为 9:16 竖屏（三战线纵向堆叠，类似《漫威终极逆转》）：135x240 截图同时展示全部 6 种风格、13 张卡（上下三排战线 + 底部错层手牌），并用 12 根蛛丝绑定中央翻面卡牌；卡牌底面均高于地板且同类相邻卡错开 Z/角度，无穿地、无 3D 穿插。

## 边框氛围特效

每张卡带 `aura` 字段（`0..4`），在卡框之上叠加氛围层：

| aura | 名称 | 效果 |
| --- | --- | --- |
| 0 | `none` | 无 |
| 1 | `ember` | 暖色余烬火焰舔舐边框 |
| 2 | `frost` | 冰晶/霜冻冷边 |
| 3 | `toxic` | 绿色毒泡光晕 |
| 4 | `radiant` | 金色扫光圣辉 |

`Stats.auraPixels` 统计氛围命中；4 种 aura 画面两两互异。

## 蛛丝捆绑效果

场景中的 `silk` 行会在所有卡牌与地面之上绘制 3D 蛛丝（抛物线垂坠 + 发光核心 + 锚点结），支持 4 种效果：

| kind | 名称 | 效果 |
| --- | --- | --- |
| 0 | `thread` | 单根蛛丝：两端锚点结 + 下垂曲线 + 冷白发光 |
| 1 | `twin cinch` | 双股束带：两根平行丝线（一光滑一绞纹）+ 锚点结 |
| 2 | `twist lash` | 绞纹抽绳：低垂度紧绷 + 明暗螺旋绞纹 |
| 3 | `beaded barb` | 串珠倒刺：丝线上 25%/50%/75% 三颗琥珀珠 + 两端锚点结 |

`Stats` 暴露 `silkPixels`、`silkCurves`、`silkKnots`。

## 打出特效：单路与全局

- `lane_fx <lane 0..2> <kind 0..4> <phase>` — 单路命中/打出特效：
  `0` 新星金环光爆、`1` 3D 闪电链、`2` 火焰柱、`3` 三环漩涡、`4` 绿色治疗光。
- `global_fx <kind 0..4> <phase>` — 全局特效：
  `0` 极光飘带、`1` 雷暴云 + 屏幕闪电、`2` 扩散冲击波、`3` 金色圣光、`4` 虚空星云。

`Stats.laneFxPixels` / `Stats.globalFxPixels` 统计后处理差分；5 种 lane_fx 与 5 种 global_fx 均逐项渲染出非空且两两互异的画面。

## 卡牌交互姿态

`select <cardIdx> <lift 0..1.2> <yawDelta -60..60>`（idx `-1` 关闭）会抬起并偏转选中卡，叠加脉动 `SelectRim` 边框与 3D 地面光环/浮尘（`selectPixels > 0`）。展示脚本会选中像素手牌 "Pixelia"。

## 3D 动画与展示

- `src/Anim.wang` 生成确定性 3D 动画帧：`DrawFrame`（竖屏：牌从底部牌堆背面飞至画面中央翻开，再落入底部手牌，带轨迹光点与落点爆闪）、`PackFrame`（竖屏：卡包两半裂开后退到牌后，光柱/爆闪，5 张风格 0..4 卡按 Z 深度错层扇形展开翻面）、`InteractFrame`（选中手牌抬起 + 边框高亮 + 地面光环 + 浮尘光点）。
- `src/Showcase.wang` 以 270x480 竖屏渲染并保存 7 张帧：`cardbattle-draw-1/2/3.png`、`cardbattle-pack-1/2/3.png`、`cardbattle-interact.png`，并报告 `drawDiffer` / `packDiffer` / `sparks`。

## 运行

```bash
wang run src/main.wang
```

输出确定性截图：

- `build/shots/cardbattle-flip-a.png` — 135x240 竖屏静止姿态（13 卡、6 风格、aura、单路/全局特效、中央翻牌）
- `build/shots/cardbattle-flip-b.png` — 再翻转 +26°，露出加厚的镭射卡边
- `build/shots/cardbattle-draw-1/2/3.png`、`cardbattle-pack-1/2/3.png`、`cardbattle-interact.png` — 3D 动画与交互展示帧

## 场景格式

```
theme 0                  # 0 深空竞技场，1 翡翠竞技场
camera ex ey ez tx ty tz fov
lane x z w d             # 恰好 3 条战线
card name cost power x y z yaw owner rarity style art_r art_g art_b aura
silk ax ay az bx by bz sag thickness kind
lane_fx lane kind phase
global_fx kind phase
select idx lift yawDelta
```

- `yaw` 角度：`0` 正对相机，`180` 显示卡背，中间角度同时显示卡牌厚度边与全息光泽。
- `owner`：`0` 己方场上，`1` 敌方场上，`2` 己方手牌，`3` 敌方手牌。
- `rarity`：`0` 普通，`1` 稀有，`2` 史诗（全息条带），`3` 传说（整卡镭射）。
- `style`：`0` cosmic，`1` anime，`2` spider，`3` gilded，`4` pixel，`5` booster。
- `aura`：`0` none，`1` ember，`2` frost，`3` toxic，`4` radiant。
- `silk`：3D 蛛丝端点、垂坠 `sag`（0..2.5）、半径 `thickness`（0.006..0.12）、效果 `kind` 0..3。
- `lane_fx` / `global_fx` 的 `phase` 范围 `[0, 6.2832]`；`select` 的 idx 必须存在或 `-1`，lift `0..1.2`，yawDelta `-60..60`。
- `cost` 0..12，`power` 0..99，绘制在金色/红色圆珠中。
- 解析错误码包含 `bad_card`、`bad_silk`、`bad_lane_fx`、`bad_global_fx`、`bad_select`、`bad_line`。

## 资源

- `src/resources/manifest.json` — 模板清单（v0.5.0）与能力列表。
- `src/resources/default-scene.txt` — 3 战线 13 张牌覆盖 6 种风格/aura，12 根蛛丝（4 种 kind），3 个单路特效 + 1 个全局特效。
- `tests/resources/sample-scene.txt` — 独立翡翠主题夹具：4 张牌、4 种风格/aura，4 根蛛丝各覆盖一种 kind，2 个单路特效 + 1 个全局特效。

## 对外 API

- `src/CardScene.wang` — `ParseScene`、`DefaultScene`、`FindFlipIndex`、`StyleName`、`AuraName` 与卡/战线/蛛丝/特效/场景模型。
- `src/CardRender.wang` — `TraceCard`、`ShadeFront`、`ShadeBack`、`ShadeFloor`、`HoloStrength`、`NumberPixel`、`Render`、`StatsNew`（含 silk/aura/laneFx/globalFx/select 计数）。
- `src/CardDemo.wang` — `RunDemo`、`DemoReport`。
- `src/Resources.wang` — `ManifestJson`、`ValidateManifest`、`ValidateScene`。
- `src/Anim.wang` — `DrawFrame`、`PackFrame`、`InteractFrame`、`AnimFrame`。
- `src/Showcase.wang` — `RunShowcase`、`ShowReport`。

## 测试

3 个测试文件共 8 个用例，VM 与 native 双模式：

```bash
wang test tests/CardTemplate.test.wang
wang test tests/Resources.test.wang
wang test tests/Fixture.test.wang
wang test --native tests/CardTemplate.test.wang
wang test --native tests/Resources.test.wang
wang test --native tests/Fixture.test.wang
```

英文文档见 [README.md](README.md)。
