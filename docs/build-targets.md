# 扩展构建目标

在编辑器打开「文件 → 平台构建设置」。Windows、鸿蒙 HarmonyOS 和项目自定义目标共用同一份平台列表。平台多时用滚轮或箭头翻页。选择目标可查看应用标识、版本、分辨率、场景和输出目录。开发模式只影响本次配置。导出会写入目标目录，构建还会执行项目脚本，第二次点击「信任并构建」才启动。一旦授权，脚本拥有本机用户权限。请先检查脚本及其导入的代码。

## 添加、移除和恢复

- 点列表上方的 **+**，输入 ID 并选「添加平台」。首次添加会创建可运行的示例，把启动场景导出为 `game.scene`。点下方的 `target.json` 或 `Build.wang` 在 code 中编辑，重新打开构建设置即可读取改动。
- 导入第三方目标时选「从 Git 安装」，填写 ID、HTTPS 仓库地址和完整提交 SHA。打开前请先审核源码。
- 选中项目目标后点 **−** 并确认。源码保存在 `Editor/BuildTargets/.removed/<id>/`。再次点 **+** 输入原 ID 即可恢复，也可以用「选择已移除项」依次查看。内置平台保持可选。移除平台不会删除构建产物。
- CLI 的 `be target Add -Project <绝对路径> -Target <id> -Trusted` 用于新建或恢复，`Remove` 用于移除。两个命令均不会运行脚本。

## 本地扩展

在引擎源码目录运行以下 PowerShell 命令，把[示例](../editor/examples/build-target/Build.wang)放进已有工程。编辑器和引擎均无需重新编译。

```powershell
$project = (Resolve-Path ../MyGame).Path
New-Item -ItemType Directory "$project/Editor/BuildTargets" -Force
Copy-Item -Recurse editor/examples/build-target "$project/Editor/BuildTargets/scene-pack"
pwsh -NoProfile -File tools/be.ps1 target List -Project $project
pwsh -NoProfile -File tools/be.ps1 target Plan -Project $project -Target scene-pack
pwsh -NoProfile -File tools/be.ps1 target ExportConfig -Project $project -Target scene-pack -Development
pwsh -NoProfile -File tools/be.ps1 target Build -Project $project -Target scene-pack -Development -Trusted
```

`scene-pack` 把启动场景打成 `build/targets/scene-pack/game.bescene`。用 code 打开同目录下的两个文件即可调整平台清单和打包逻辑。修改脚本后再次构建即生效。此目录不参与 Inspector 等编辑器扩展的热重载。

目标放在 `Editor/BuildTargets/<id>/`。ID 用小写字母开头，最多 32 个字符，其余字符可用小写字母、数字、下划线和短横线。保留内置平台名和 Windows 设备名。每个目标必须包含 `Build.wang` 及 UTF-8 的 `target.json`，示例如下。

```json
{
  "format": "be.build-target/1",
  "id": "scene-pack",
  "name": "Scene package",
  "nameZh": "场景包",
  "artifact": "bescene",
  "settings": {"quality": 2}
}
```

## BuildConfig

`List` 和 `Plan` 只读。导出和构建会原子更新 `build/targets/<id>/BuildConfig.json`。构建时工作目录为工程根目录，Wang 入口从 `os.args().Get(0)` 读取配置相对路径。失败时以非零状态退出。配置类型见 [TargetBuildConfig.wang](../src/tools/TargetBuildConfig.wang)，读取后先检查 `error`。生成配置不会重写源场景或应用身份。

| 字段 | 类型 | 来源 |
| --- | --- | --- |
| format | string | 固定为 `be.target-build-config/1` |
| target, name, artifact | string | 目标 ID、名称、产物类型 |
| output, scene | string | 项目相对输出目录、启动场景 |
| applicationId, version, build | string | 项目应用标识、版本和构建号 |
| width, height | int64 | 玩家设置，范围 240 到 8192 |
| development | bool | 本次构建模式 |
| settings | object | 扩展提供的公开选项 |

## 安装 Git 扩展

只接受 HTTPS 仓库和完整的 40 位提交 SHA。扩展可放仓库根目录或 `Editor/BuildTargets/<id>/`。先审查指定版本，再执行安装。

```powershell
pwsh -NoProfile -File tools/be.ps1 target Install -Project $project -Target scene-pack -Repository $url -Commit $sha -Trusted
```

安装只提取目标清单和 Wang 源码，保留来源、提交和文件摘要，拒绝覆盖现有目录。安装不运行扩展。更新前请在项目版本控制中保存本地改动，把已有目录备份到项目以外再安装新提交。签名密钥和访问凭据留在外部工具中。

[鸿蒙](../platforms/harmonyos/SKILL.md)默认可选，可由项目提供同名 `harmonyos` 扩展接管实际打包。后续不安排该平台专项维护和回归。
