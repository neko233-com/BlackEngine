# BlackEngine-template-CardBattle

自包含纯 Wang 3D 卡牌战斗模板：三路战场、透视相机、带真实厚度的定向卡牌薄盒、翻牌中段扫动、多风格程序化卡面/卡背、稀有度边框、全息镭射、费用/战力圆珠与数字点阵、圆角裁切、发光战线与地面软阴影。无 GPU、无 FFI，渲染器内部不碰文件系统，只读取文本场景并用 stored DEFLATE 输出 PNG。

## 卡面风格

每张牌用 `style` 选择正反面风格：

| style | 名称 | 正面 | 背面 |
| --- | --- | --- | --- |
| 0 | `cosmic` | 能量射线、菱形徽记、星点、全息条带 | 星盘同心环 + 四芒星徽记 |
| 1 | `anime` | 粉彩天空 + 赛璐璐二次元头像（头发/大眼/腮红）、缎带铭牌 | 粉彩波纹 + 大爱心 + 星点 |
| 2 | `spider` | 红蓝蛛丝战衣、黑色蛛网面罩、白色斜切大眼、漫画网点半调背景、黑底红蓝铭牌 | 红底放射蛛网 + 白色蜘蛛徽记 + 蓝钻纹带 + 白色角星 |
| 3 | `gilded` | 象牙金雕花边框、拱形画窗、手绘日月徽章、卷轴铭牌 | 金色星盘环 + 日月徽记 + 罗盘星 |

默认场景单张 160x120 截图同时展示四种风格，并用 12 根蛛丝绑定中央卡牌。

## 蛛丝捆绑效果

场景中的 `silk` 行会在所有卡牌与地面之上绘制 3D 蛛丝（抛物线垂坠 + 发光核心 + 锚点结），支持 4 种效果，默认场景全部覆盖：

| kind | 名称 | 效果 |
| --- | --- | --- |
| 0 | `thread` | 单根蛛丝：两端锚点结 + 下垂曲线 + 冷白发光 |
| 1 | `twin cinch` | 双股束带：两根平行丝线（一光滑一绞纹）+ 锚点结 |
| 2 | `twist lash` | 绞纹抽绳：低垂度紧绷 + 明暗螺旋绞纹 |
| 3 | `beaded barb` | 串珠倒刺：丝线上 25%/50%/75% 三颗琥珀珠 + 两端锚点结 |

`Stats` 暴露 `silkPixels`（蛛丝覆盖像素）、`silkCurves`（绘制曲线数）、`silkKnots`（锚点结+串珠数）。测试逐项验证 4 种 kind 画面互异、线宽越大覆盖像素越多、sag 改变曲线、锚点与曲线中点像素亮度。

## 运行

```bash
wang run src/main.wang
```

输出确定性的 160x120 截图：

- `build/shots/cardbattle-flip-a.png` — 中间的传说宇宙卡停在翻牌中段
- `build/shots/cardbattle-flip-b.png` — 再翻转 +26°，露出加厚的镭射卡边

## 场景格式

```
theme 0                  # 0 深空竞技场，1 翡翠竞技场
camera ex ey ez tx ty tz fov
lane x z w d             # 恰好 3 条战线
card name cost power x y z yaw owner rarity style art_r art_g art_b
silk ax ay az bx by bz sag thickness kind
```

- `yaw` 角度：`0` 正对相机，`180` 显示卡背，中间角度同时显示卡牌厚度边与全息光泽。
- `owner`：`0` 己方场上，`1` 敌方场上，`2` 己方手牌，`3` 敌方手牌（决定描边强调色）。
- `rarity`：`0` 普通，`1` 稀有，`2` 史诗（全息条带），`3` 传说（整卡镭射）。
- `style`：`0` cosmic，`1` anime，`2` spider，`3` gilded。
- `silk`：3D 蛛丝端点、垂坠 `sag`（0..2.5）、半径 `thickness`（0.006..0.12）、效果 `kind` 0..3。
- `cost` 0..12，`power` 0..99，绘制在金色/红色圆珠中。

## 资源

- `src/resources/manifest.json` — 模板清单与能力列表。
- `src/resources/default-scene.txt` — 3 战线 9 张牌覆盖四种卡面/卡背风格，12 根蛛丝（4 种 kind）绑定中央卡牌与邻近卡/战场。
- `tests/resources/sample-scene.txt` — 独立翡翠主题夹具，4 张牌 4 种风格，4 根蛛丝各覆盖一种 kind。

## 对外 API

- `src/CardScene.wang` — `ParseScene`、`DefaultScene`、`FindFlipIndex`、`StyleName` 与卡/战线/场景模型。
- `src/CardRender.wang` — `TraceCard`、`ShadeFront`、`ShadeBack`、`ShadeFloor`、`HoloStrength`、`NumberPixel`、`Render`、`StatsNew`（含 silkPixels/silkCurves/silkKnots）。
- `src/CardDemo.wang` — `RunDemo`、`DemoReport`。
- `src/Resources.wang` — `ManifestJson`、`ValidateManifest`、`ValidateScene`。

## 测试

3 个测试文件共 6 个用例，VM 与 native 双模式：

```bash
wang test tests/CardTemplate.test.wang
wang test tests/Resources.test.wang
wang test tests/Fixture.test.wang
wang test --native tests/CardTemplate.test.wang
wang test --native tests/Resources.test.wang
wang test --native tests/Fixture.test.wang
```

英文文档见 [README.md](README.md)。