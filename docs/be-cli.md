# be-cli

Unity-CLI 风格命令行，统一使用 pwsh 7。

```powershell
pwsh -NoProfile -File tools/be-cli.ps1 help
pwsh -NoProfile -File tools/be-cli.ps1 doctor
pwsh -NoProfile -File tools/be-cli.ps1 ext list
```

## 项目级扩展

把脚本放到 `.be/commands/<name>.ps1`，即可用 `pwsh -NoProfile -File tools/be-cli.ps1 <name> [args]` 调用，参数以单个字符串传入脚本的 `$Args`。仓库自带 `.be/commands/hello.ps1` 示例。

内置命令：`help/status/check/build/test/render/shots/pack/doctor/ext list/ext new`。

`doctor` 实测输出：`pwsh=7.7.1 / wang=True / jdk27=True / adb=True / iOS=blocked`。