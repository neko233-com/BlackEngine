# 引擎内置字体

两款静态 Regular TTF 覆盖简体中文和英语，另有 OpenType CFF 的 STIX General 用于数学符号及 CFF 动态轮廓验收。三者均可随商业游戏分发；保留对应版权声明与 [SIL OFL 1.1](https://openfontlicense.org/open-font-license-official-text/)，禁止单独售卖字体文件。修改字体时请遵守各自许可证中的保留名称等条款。

| 字体 | 来源 | 格式/许可 |
|---|---|---|
| [Noto Sans SC](https://fonts.google.com/specimen/Noto+Sans+SC) | [Regular v41](https://fonts.gstatic.com/s/notosanssc/v41/k3kCo84MPvpLmixcA63oeAL7Iqp5IZJF9bmaG9_FnYxNbPzS5HE.ttf) | TTF glyf / [OFL](OFL-NotoSansSC.txt) |
| [Noto Serif SC](https://fonts.google.com/specimen/Noto+Serif+SC) | [Regular v36](https://fonts.gstatic.com/s/notoserifsc/v36/H4cyBXePl9DZ0Xe7gG9cyOj7uK2-n-D2rd4FY7SCqyWv847hdDWC.ttf) | TTF glyf / [OFL](OFL-NotoSerifSC.txt) |
| [STIX General](https://github.com/stipub/stixfonts) | `STIXGeneral.otf` Regular | OTF CFF1 / [OFL](OFL-STIXGeneral.txt) |

从仓库根目录生成项目使用的图集。无需安装字体或访问网络。

```powershell
pwsh -NoProfile -STA -File tools/cook-font.ps1 -Corpus assets/fonts/sample.txt -Family Sans -Ascii -Size 24 -OutDir build/menu-font
```

换成项目实际语料，指定尚未创建的输出目录。将生成目录连同许可一起分发。未收入图集的动态文本需要补充语料。参见[生成说明](../../docs/font-cook.md)和 [Wang 渲染示例](../../docs/font-atlas.md)。

## 运行时动态字体（无需预烘焙图集）

同一批 TTF 与 OpenType CFF OTF（如 STIX General）可直接由 `src/ui/DynamicFont.wang` 运行时解析与抗锯齿绘制，`src/ui/FontHotLoader.wang` 负责按 locale 栈选择字体并事务式热替换，配合可选 `packages/i18n` 的区域字体描述符使用。无需 `cook-font.ps1` 生成静态图集，适合任意字号、CJK/拉丁混排和按地区热加载字体。CFF2 暂不支持并显式报错。说明与验收见 [动态 TTF/OTF 字体](../../docs/dynamic-font.md)。
