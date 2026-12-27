---
name: blackengine-harmonyos
description: 在构建设置选择鸿蒙并把 BuildConfig 交给项目自己的打包工具。
---
# 鸿蒙 HarmonyOS

在编辑器按 Ctrl+Shift+B，在目标平台列表直接选择「鸿蒙 HarmonyOS」。可以直接导出 `build/targets/harmonyos/BuildConfig.json`，也可以用 `be target ExportConfig -Project <绝对路径> -Target harmonyos`。

引擎提供平台选项和配置导出。需要生成 HAP 时，由项目提供 `Editor/BuildTargets/harmonyos/target.json` 与 `Build.wang`，接入自己的鸿蒙 SDK、宿主、签名和打包流程。仅选择或导出不会运行项目代码，也不会生成 HAP。参见[平台扩展](../../docs/build-targets.md)。

按项目要求，后续不安排鸿蒙专项维护、回归、设备测试、SDK 安装或发布门禁。平台工具链由扩展提供方自行维护。
