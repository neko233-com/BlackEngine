# 引擎内置字体

两款静态 Regular TTF 均覆盖简体中文和英语。UI 正文建议用 Sans，标题和叙事可以用 Serif。它们可随商业游戏分发。保留对应版权声明与 [SIL OFL 1.1](https://openfontlicense.org/open-font-license-official-text/)，禁止单独售卖字体文件。修改字体时请遵守各自许可证中的保留名称等条款。

| 字体 | Google Fonts 原始文件 | 许可 |
|---|---|---|
| [Noto Sans SC](https://fonts.google.com/specimen/Noto+Sans+SC) | [Regular v41](https://fonts.gstatic.com/s/notosanssc/v41/k3kCo84MPvpLmixcA63oeAL7Iqp5IZJF9bmaG9_FnYxNbPzS5HE.ttf) | [OFL](OFL-NotoSansSC.txt) |
| [Noto Serif SC](https://fonts.google.com/specimen/Noto+Serif+SC) | [Regular v36](https://fonts.gstatic.com/s/notoserifsc/v36/H4cyBXePl9DZ0Xe7gG9cyOj7uK2-n-D2rd4FY7SCqyWv847hdDWC.ttf) | [OFL](OFL-NotoSerifSC.txt) |

从仓库根目录生成项目使用的图集。无需安装字体或访问网络。

```powershell
pwsh -NoProfile -STA -File tools/cook-font.ps1 -Corpus assets/fonts/sample.txt -Family Sans -Ascii -Size 24 -OutDir build/menu-font
```

换成项目实际语料，指定尚未创建的输出目录。将生成目录连同许可一起分发。未收入图集的动态文本需要补充语料。参见[生成说明](../../docs/font-cook.md)和 [Wang 渲染示例](../../docs/font-atlas.md)。
