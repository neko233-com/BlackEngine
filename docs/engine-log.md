# Logger 和 DebugConsole

## 项目配置

新建 2D、3D 和 HD2D 项目会生成 `src/Logger.wang` 和 `logger.settings.json`。已有项目可以使用相同的配置。缺省文件或省略的字段采用以下默认值。

```json
{
  "debug": false,
  "info": true,
  "warn": true,
  "error": true,
  "DebugConsole": false
}
```

配置只接受以上布尔字段。改完后重新打包。内部测试包可单独启用 `DebugConsole`，打开窗口不会自动开启 debug。窗口内修改仅影响当前会话。发布前关闭窗口，不要把凭据或玩家隐私写进日志。

## 游戏代码

```wang
import "Logger.wang" as Logger;

fn Boot() {
    Logger.SetEnabled("debug", true);
    Logger.SetEnabled("warn", false);
    if (Logger.Enabled("debug")) { Logger.Debug("loading scene"); }
    Logger.Info("ready");
    Logger.Warn("hidden");
    Logger.Error("asset missing");
}
```

四个开关互不影响。未知级别返回 false。消息以单行 UTF-8 发送，换行符替换为空格。需要拼接大字符串时，先调用 `Enabled`。日志只用于诊断，模拟逻辑不能根据开关或窗口状态决定游戏结果。

旧项目迁移时，把引擎的 `src/core/Logger.wang` 原样复制到游戏的 `src/Logger.wang`，将上面的 import 加到游戏脚本，并在 `src/gameplay.wang` 公开下面的函数。只替换诊断输出，保留帧、存档、验证和其他机器可读协议。项目有显式模块清单时，要允许游戏入口导入 Logger。

```wang
pub fn PlayerLogs(mask: int64) -> string { return Logger.TakeLogs(mask); }
```

独立运行脚本时输出到标准输出。原生 Player 在创建会话之前写入初始掩码，位值按 debug、info、warn、error 依次为 1、2、4、8。宿主在 Wang 逻辑线程读取完姿态后调用 `project_logs`，先复制返回字符串再发起下一次 VM 调用。每次读取会清空缓冲区，单批最多保留 16384 个字符串长度单位，超额丢弃。无此导出的旧字节码仍可运行。Web 和小游戏在帧协议之外传输日志，跳过重放时重复的启动记录。启用交互窗口时，浏览器和小游戏由宿主执行最后一级过滤。

## 打包后的入口

| Player | 日志桥接 | DebugConsole 操作 |
| --- | --- | --- |
| Android | Logcat，保留独立的私有事件文件 | 点击右下角按钮，切换级别、滚动、清空 |
| iOS | NSLog | 点击右下角按钮，切换级别、滚动、清空 |
| Web | 对应的 console 方法 | 点击右下角按钮，支持搜索、筛选、清空 |
| 微信、抖音、TapTap 标准 Wang 小游戏 | 小游戏 console | 三指触摸，选择查看、切换级别或清空。要求宿主支持操作菜单和弹窗 |
| macOS Metal、Linux Vulkan | 标准输出 | F10 展开或收起，1 至 4 切换级别，C 清空，Page Up 和 Page Down 翻看 |
| Windows 原生 Player | OutputDebugStringW 和标准错误 | 独立调试终端，F10 隐藏或显示，在终端内按 1 至 4 或 C。已有父终端时沿用原有输出 |

历史缓冲最多保留 256 条。Windows 由系统终端维护滚动记录。Linux 复用字幕绘制通道，展开时暂时占用字幕位置。Android、iOS 和 Web 关闭时不会打包窗口文件或窗口类。新增 UI 提供简体中文、繁体中文和英语。自定义原生壳、独立展示包与第三方构建提供器需要自己对接日志接口。

## 确定性日志和路由

`src/core/EngineLog.wang` 提供独立实例。用 `LogCreate("info", "text", clock_ms, 0)` 创建，按需添加 sink。构造参数仍接受旧的 trace 和 off，分别初始化为全开和全关。事件只接受四级。用 `LogSetEnabled(l, level, on)` 和 `LogEnabled(l, level)` 设置和读取开关。`LogWrite` 在分配序号、格式化和分发前过滤，未知级别设置错误码。

- `LogCreateForPlatform` 添加平台输出和有界历史，非正容量默认 256。未知平台仅保留内存记录。`LogDefaultSink` 表示目标约定，`LogNativeOutputEnabled` 表示当前游戏 VM 已连接到宿主，不能据此推断设备通过了测试。
- `LogAddSink` 支持 memory、file、console、platform 和 null。file 和 console 保留原有内存缓冲语义。platform 另外向 Logger 发送消息。
- `LogRoute` 按级别、模块、消息子串组合匹配。同一记录只发给每个目标一次。没有规则时发送到全部已启用的目标。
- `LogDump` 和 `LogFlush` 返回非破坏性快照，后者包含计数。时间由调用方提供。text 使用 UTC，json 使用固定字段顺序。环形缓冲按从旧到新的顺序读取。
- `packages/wang-log` 保留结构化记录与字段，派生 Logger 共享级别开关。使用 `SetLevel` 可重新按阈值初始化。

## 验证

```powershell
pwsh -NoProfile -File ./tools/be.ps1 impact src/core/Logger.wang src/core/EngineLog.wang src/runtime/DebugConsole.wang src/platform/EmbeddedGame.wang
pwsh -NoProfile -File ./tools/be.ps1 test Logger EngineLog DebugConsole BeStdlib SignedPlayerCode
pwsh -NoProfile -File ./tools/test-logger.ps1
node --test web/gameplay.test.mjs web/position-hud.test.mjs
```
