# 可选的区域与商店资源审核

每份构建显式选择一套区域和商店资源，同一产物对所有人使用相同内容。默认关闭，不扫描项目的审核目录。没有远程开关或用户识别逻辑。未安装模块的项目和普通模板无需修改。

## 配置

以示例渠道 `cn/shop` 为例，新增工程内的 `audit/cn/shop.json`。两个标识均由小写字母开头，可包含小写字母、数字、下划线和连字符，最长 32 位。选中的配置必须显式写入布尔值 `true`。停用时去掉命令的配置参数。显式选择缺失或已停用的配置会报错，避免误出普通资源。

```json
{
  "format": "blackengine.audit/1",
  "enabled": true,
  "source": "adjacent",
  "files": ["assets/sprites.png"],
  "folders": ["assets/sp"]
}
```

| 原文件 | 必需替代文件 |
| --- | --- |
| `assets/sprites.png` | `assets/sprites_audit.png` |
| `assets/sp/menu.sp` | `assets/sp/menu_audit.sp` |
| `assets/sp/run.skel.bytes` | `assets/sp/run.skel_audit.bytes` |
| `assets/sp/hero.atlas` | `assets/sp/hero_audit.atlas` |

- `adjacent` 为默认值，替代文件与原件相邻。不同商店使用同名、不同内容时选择 `profile`，把替代件放在各自的 `audit/cn/shop/assets/…` 下。应用读取的相对路径不带渠道前缀。
- `files` 逐一列举。专用素材目录 `folders` 会递归选择 SP、SKEL、BYTES、ATLAS、SPINE、JSON、TXT、PNG、JPG、JPEG、BMP、WebP、GIF、TGA、KTX、KTX2、SVG、AVIF、PSD。已有后缀的文件不再重复加入。不要把场景、代码或不同用途的 JSON 混入素材目录。
- 命名按最后一个扩展名处理，保留大小写。原件路径含 `assets/` 最长 4090 个 UTF-16 代码单元，文件名最长 249。插入 `_audit` 后相对路径最长 4096，单段最长 255。映射不包含 `audit/cn/shop/` 等存储前缀。相邻替代文件需要生成 GUID 时还要给 `.meta` 预留 5 个单元，详见[长路径预算](windows-long-paths.md)。
- 每份映射最多 65536 对，含表头的 UTF-8 映射表不超过 16 MiB。重复、越界、大小写错误、缺件、空文件、硬链接和重解析路径都会失败。多页 Spine 文本图集中的每页必须指向同批次内正确命名的替代图。图集以空行划分页，页名相对图集所在目录。程序不改写美术源文件，也不从原图自动生成审核图。

## 验证与消费

从引擎根目录运行，`stage` 输出目录必须是工程外尚不存在的新目录。暂存仅包含替代资源、哈希清单和路径映射。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 audit check ./Game cn/shop
pwsh -NoProfile -File ./tools/be.ps1 audit stage ./Game cn/shop ./Game-cn-shop
pwsh -NoProfile -File ./tools/test-asset-audit.ps1
```

长路径增量验收在 macOS 上运行了 [Audit.test.wang](../packages/asset-audit/tests/Audit.test.wang)，VM 和 native 各通过 7 项。用例包含补充平面字符、后缀恰好填满文件名、替代路径恰好达到 4096 和超限拒绝。此结果针对映射解析，Windows 实际文件读写及发行包仍待验证。

- SP、Spine、自有格式用 [Wang 资源映射组件](../packages/asset-audit/README.md) 加载 `audit.tsv` 并将替代路径绑定到暂存根。未选择的路径仍归原资源库。未提供通用 SP 二进制依赖重写或完整 Spine 工程预览。校验覆盖清单和标准文本图集的页引用，不检查画面是否符合特定商店条款。
- 内置纹理和音频用专门的资源图配置，只列出直接绑定的叶文件。例如 demo2d 可仅列 `assets/sprites.png` 和 `assets/sprites-night.png`。用 `tools/project-graph.ps1 -Project ./Game -AuditProfile cn/shop` 查看 `Selected`，并单独检查 `-AssetGroup night`。未列出的组仍用原件。多层纹理描述文件需自行维护内部依赖。
- 项目 Player 入口可选 `-AuditProfile cn/shop`，要求整份配置都对应资源图纹理或音频，不能同时启用热更新、对照、代码监听或仅场景读回。这个入口不会自动收集自定义文件。实际发行应使用独立输出目录，逐组复核最终资产及哈希。本轮只验证到图绑定、临时贴图烘焙与 Wang 文件读回，未打包或送审。
