# be-cli

Unity-CLI 风格命令行，统一使用 pwsh 7。

```powershell
pwsh -NoProfile -File tools/be-cli.ps1 help
pwsh -NoProfile -File tools/be-cli.ps1 doctor
pwsh -NoProfile -File tools/be-cli.ps1 ext list
```

## 项目级扩展

把脚本放到 `.be/commands/<name>.ps1`，即可用 `pwsh -NoProfile -File tools/be-cli.ps1 <name> [args]` 调用，参数以单个字符串传入脚本的 `$Args`。仓库自带 `.be/commands/hello.ps1` 示例。

内置命令：`help/status/check/build/test/render/shots/pack/project/player/verify-project/live/doctor/ext list/ext new`。相对路径从引擎根目录计算。

- `pwsh -NoProfile -File tools/be-cli.ps1 project -Action Info -Project build/islands`：一行 JSON，包括当前应用、资源组和输出路径；不编译工程。
- `pwsh -NoProfile -File tools/be-cli.ps1 player windows -Project build/islands`：编译可信项目；追加 `-VerifyInstall` 才安装。
- `pwsh -NoProfile -File tools/be-cli.ps1 verify-project -Project build/islands -Installed -MuMu`：读取四端交付物和本机安装，重新启动已经安装的 MuMu 应用。详见[项目身份](project-identity.md)。

`doctor` 实测输出：`pwsh=7.7.1 / wang=True / jdk27=True / adb=True / iOS=blocked`。