# Web 播放器边玩边下

使用现有 [BE4 整组更新](bundles.md) 配置发行 Web 播放器。启动时先从本地恢复已接受的内容，没有可用缓存时使用内置资源。游戏逻辑、渲染提交和签名更新使用页面的同一事件循环，不创建 Worker。请求、Web Crypto 校验及 IndexedDB 事务使用异步接口，确认激活前游戏继续使用当前版本。默认启动时检查一次，前台每 30 秒再检查。若需要从第一帧起完全由宿主决定何时下载，在本地打包配置 `updates.json` 中保留原有字段并添加 `"bundleManual": true`。手动模式启动时只恢复本地内容。

## 在关卡切换前预取

在同一播放器页面的宿主模块中导入 [updates.mjs](../web/updates.mjs)。播放器初始化更新会话后，`bundleDownloads()` 返回当前 BE4 控制器。无整组更新或会话已关闭时返回 `null`。

```js
import {bundleDownloads} from "./updates.mjs";

export async function preloadNextRelease(renderProgress) {
  const updates = bundleDownloads();
  if (!updates) return false;
  const unsubscribe = updates.subscribe(({phase,bytes,totalBytes}) => {
    renderProgress(phase, totalBytes ? bytes / totalBytes : 0);
  });
  try {
    const result = await updates.prefetch();
    return result.phase === "prefetched";
  } finally {
    unsubscribe();
  }
}

export async function enterCheckpoint() {
  const updates = bundleDownloads();
  if (!updates?.status.prefetched) return;
  const result = await updates.activate();
  if (result.phase === "error") console.warn(result.error);
}
```

让加载按钮或关卡事件异步触发 `preloadNextRelease`，不要让绘制循环等待下载完成。进入可切换的游戏节点后再调用 `enterCheckpoint`。

| 操作 | 行为 |
|---|---|
| `prefetch()` | 校验签名、版本、目录和灰度，只缓存所选组的缺失或损坏块。不会准备 GPU 资源、修改激活指针或抬高版本下限 |
| `activate()` | 使用本次更新会话最近成功预取的签名描述，再次验证目录和全部块，离线准备并提交。缺块时保留当前版本并报告错误 |
| `update()` | 立即从源检查并应用最新可用版本。失败后可重试，已校验块可复用 |
| `cancel()` | 暂停自动检查，取消排队请求和可中断的当前下载，保留已验证块。返回是否发出了取消请求。以原请求的最终状态为准 |
| `resume()` | 恢复定期检查并立即检查一次。可能直接激活新版本 |

手动预取、激活、更新或取消后，自动检查保持关闭，直到调用 `resume()`。这个选择只在当前会话有效。相同请求共享 Promise，最多一个正在执行和一个待执行请求，新的手动请求替换旧的待执行请求。调用 `subscribe(fn)` 会立即收到当前状态，返回的函数用于取消订阅。`status` 为最近状态，`automatic` 表示自动轮询开关。

## 进度与失败边界

- `active` 为当前会话确认激活的版本号，0 表示内置版本。`version` 是本次校验到的资源版本。`bytes / totalBytes` 和 `chunks / totalChunks` 按唯一分块计算，重复引用只计一次。`cachedBytes` 与 `downloadedBytes` 分开统计通过校验的缓存和下载内容，不包含索引、目录或尚未校验的传输字节。
- 常见过程为 `waiting`、`checking`、`downloading`。预取成功为 `prefetched`。需要激活时还会经过 `preparing`、`committing`，成功为 `active`。其他结果包括 `current`、`deferred`、`busy`、`cancelled`、`error`。本地启动结果为 `restored` 或 `embedded`。
- 自动检查串行读取分块，显式请求可同时等待两次异步读取，每次网络请求超时 8 秒。分块大小 256 KiB，当前与候选版本的唯一原始块合计上限 64 MiB。完整离线副本、运行时内存和 GPU 资源另计。一次只保存一个候选签名描述，重启后需要重新检查索引，已缓存的块可以继续使用。
- [分组依赖](asset-graph.md)、[项目签名](project-signed-updates.md)、服务器发布流程保持原样。宿主只能请求已打包的来源和选择器。每次激活一个完整资源组，未选中的组不会预取。这里没有执行远程代码或替换游戏逻辑。
- 取消发生在准备阶段时，等待准备完成并释放候选资源。进入提交阶段后不可取消。磁盘事务失败会通知渲染器丢弃候选。若磁盘已提交而渲染器失去设备，磁盘版本下限仍然保留，当前会话不会报告激活成功，待后续恢复重试。

## 离线测试

在仓库根目录用 PowerShell 7.7+ 执行。测试使用进程内临时密钥、内存事务与模拟请求，不启动网络服务或浏览器。

```powershell
. ./scripts/guard.ps1
$node = (Get-Command node).Source
Invoke-BeProcess $node @('--test','web/play-while-downloading.test.mjs','web/catalog.test.mjs','web/identity.test.mjs','web/activation.test.mjs') 120
```
