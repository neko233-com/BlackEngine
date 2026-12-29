# 异步资产加载、FileWatcher 与多场景

本轮新增一套可选的运行时资产管线：同步/异步双 API、O(1) 路径索引、内容代次与热刷新、Web 端只能异步的缓存加载器、以及可同时加载多个场景（附加场景/可选分组）的纯 Wang 场景栈。大世界分区继续由可选模块 [WorldStream](world-streaming.md) 承担，不强制导入。

## 核心原则

- **Web 优先异步**：浏览器不能阻塞等待网络，Web 端默认且唯一真正的 I/O 入口是 `web/asset_cache.mjs` 的异步 `load/refresh/pollWatches`；同步 `getSync` 只读已加载缓存，绝不假装同步抓取。
- **同步 API 保留**：本地/编辑器/缓存命中可用同步路径，语义与旧 `AssetManager` 兼容。
- **可选启用**：`SceneStack.wang`、`WorldStream.wang`、`web/asset_cache.mjs` 均按需导入，不引入全局状态，默认模板不加载。
- **高性价索引**：`AssetManager` 用 `Map<string,int64>` 路径→条目索引替代线性扫描；Web 缓存用 Map 插入序实现 O(1) LRU 与单飞请求去重；监听快路径用 stamp/大小先判，内容哈希只在必要时比较。
- **替换即刷新**：监听轮询发现内容变化时保留句柄与引用计数，递增 generation/revision 并追加事件；预算不足时保留旧内容并显式报错。

## Wang 运行时 API（`src/assets/Manager.wang`）

保留原有函数：`manager_new`、`manager_load`、`manager_acquire`、`manager_release`、`manager_is_loaded`、`manager_error`、`manager_refs`、`manager_disk_reads`。

### 同步与索引

```wang
const m = assets.manager_new();
const h = assets.manager_load_sync(m, "assets/hero.png", true, 4096); // 等价 manager_load
const again = assets.manager_lookup(m, "assets/hero.png");          // O(1) 索引，缺失 -1
```

统计与代次：`manager_hits`、`manager_misses`、`manager_generation(m,h)`、`manager_stamp`、`manager_hash`、`manager_present`、`manager_watched`、`manager_reload_count`。

### 异步请求（宿主驱动）

```wang
const req = assets.manager_request_async(m, "assets/boss.png", 10); // 高优先级数值更大；同路径 queued 去重
const next = assets.manager_next_request(m);                         // 返回 queued 中优先级最高、id 最小的请求
// Web: fetch(next).then(...) 后由宿主回调：
assets.manager_complete_async(m, next, true, bytes, stamp, hash);  // 或 false/manager_fail_async
```

- `manager_request_async`：已加载路径立即生成 `done` 请求并 acquire 一次引用，否则 `queued`。
- `manager_complete_async(m, id, exists, bytes, stamp, hash)`：exists=false 标记 `failed` 且返回 false；成功进入缓存、递增代次并追加 `loaded` 事件。
- `manager_fail_async(m, id, error)`、`manager_cancel_async(m, id)`、`manager_pending_count`、`manager_request_state`、`manager_request_error`、`manager_request_handle`、`manager_request_path`。
- 事件：`manager_event_count`、`manager_event(m,i) -> AssetEvent {kind,path,handle,generation}`。

### FileWatcher / 内容热刷新

```wang
assets.manager_watch(m, "assets/hero.png", true, bytes, stamp, content_hash);
const change = assets.manager_poll(m, "assets/hero.png", exists, bytes, stamp, content_hash);
```

`manager_poll` 返回：`0` 未变（stamp/大小未变或仅时间戳变化且哈希相同）、`1` 内容变化已重载、`2` 变缺失、`3` 重新出现、`-1` 未监听。变化时保留句柄和引用计数，若仍有引用则保持 loaded，递增 `generation`/`manager_reload_count` 并写入事件。PNG 热替换后，宿主可在 `poll==1` 时重新解码并调用 `texture.tex_swap` 保持句柄不变；Editor 当前选中 PNG 预览已由 `texture.refresh` 按字节/时间戳自动刷新。`manager_watch_count` 统计监听项。

## Web 异步资产缓存（`web/asset_cache.mjs`）

```js
import { createAssetLoader } from "./asset_cache.mjs";
const assets = createAssetLoader({ fetch, maxBytes: 32 * 1024 * 1024, maxEntries: 512 });
const bytes = await assets.load("sprites.png", { signal }); // 默认异步；并发同路径只 fetch 一次
const cached = assets.getSync("sprites.png");               // 仅缓存读取，未加载返回 null
const unwatch = assets.watch("sprites.png", (path, next, meta) => { /* 热替换回调 */ });
const changed = await assets.pollWatches();                 // 宿主帧循环或定时调用；返回变化数量
```

- `load(path,{signal,force})` 始终返回 Promise；LRU 缓存命中不触发 fetch；并发同路径通过单飞去重。
- `getSync`/`peekSync` 不执行 I/O；返回缓存字节/元数据（hash、generation、etag）。
- `refresh(path)`：强制重新获取，内容哈希变化才递增 generation/reloads 并返回 true；相同内容只更新 etag/stamp。
- `watch(path, listener)` 返回取消函数；`pollWatches()` 逐个刷新，内容变化时调用监听者；抓取失败保留旧缓存并累计 `watchErrors`。没有隐藏定时器，由游戏循环/页面空闲回调驱动。
- 预算：单资产超过 `maxBytes` 拒绝；超出 `maxBytes`/`maxEntries` 时按 LRU 淘汰；`stats()` 给出 entries/bytes/hits/misses/reloads/refreshes/deduped/evictions/fetches/watchErrors/watchers。

## 多场景同时加载与可选分区（`src/scene/SceneStack.wang`）

```wang
const st = stack.stack_new(8, 256 * 1024 * 1024); // max_active / max_bytes；<=0 表示不限制
stack.stack_add(st, "base", "assets/main.scene", "base", 0, true);
stack.stack_add(st, "dlc", "assets/dlc.scene", "dlc", 10, false); // 可选组，默认停用
stack.stack_add(st, "stream-chunk", "assets/chunks/0_0.scene", "world", 5, true);
stack.stack_load_sync(st, "base", base_scene, "r1", bytes, stamp, hash);
stack.stack_set_group_enabled(st, "dlc", true); // 一次开关同组场景，停用会卸载已加载槽
const merged = stack.stack_compose(st);            // 按 (order, 插入序) 稳定合并实体
```

- 槽位身份 `id` 稳定，记录 path/group/order/enabled/state/error/revision/generation/bytes。
- 异步 API 与 manager 同风格：`stack_request_async`（按路径/槽去重）、`stack_next_request`（优先级+id 稳定）、`stack_complete_async(stack,id,ok,scene,revision,bytes,stamp,hash,error)`、`stack_fail_async`、`stack_cancel_async`；完成前不改活动集合。
- 预算：`max_active` 限制同时加载场景数，`max_bytes` 限制总字节；超限失败且旧状态不变。
- 热刷新：`stack_refresh_sync` 相同 revision/hash 只更新时间戳返回 false；内容变化原地替换 content、递增 generation/reloads/version 并发出 changed 事件；超预算保留旧内容。
- `stack_unload` 释放槽位，`stack_slot_state/error/generation/revision/bytes`、`stack_event_count/event`、`stack_active_count/total_bytes/version` 可用于 UI/测试。
- 大世界分块继续使用既有可选 [WorldStream](world-streaming.md)：支持环/矩形半径、驻留预算、加载/卸载/应用预算、区块热更与确定性 tick；它的 I/O 仍由调用方提供，可与本模块的异步请求/监听组合。示例与测试 `tests/SceneStack.test.wang`、`tests/WorldStream.test.wang`。

## 实际接入进展

- **Wang 纹理存储**（`src/assets/Texture.wang`）：新增 `tex_request_async(st,path,priority)`、`tex_complete_async(st,request,img,ok,exists,bytes,stamp,hash,error)`、`tex_present`、`tex_watch` 与 `tex_poll(st,i,exists,bytes,stamp,hash,img)`。监听轮询返回 1/3 时在同一纹理条目、句柄和引用计数上执行 `tex_swap` 重新编码；返回 2 标记 absent、3 恢复并换像素、0 只更新时间戳；异步完成失败/取消显式返回 false。测试：`tests/TextureAsset.test.wang` 11/11（解释器 + native，含同 stamp/同大小内容哈希变化）。
- **Web 玩家真实取资源路径**（`web/player.mjs`）：顶部 `asset(path)` 改用 `createAssetLoader`，`wang_wasm.wasm`、`bundle.json`、`updates.json`、`base.betex`、`base.beaudio`、WGSL 资源共用异步单飞/LRU 缓存；`node --check web/player.mjs` 与 `node --test web/asset_cache.test.mjs` 通过。
- **附加场景进入软件渲染管线**：`tests/SceneStack.test.wang` 用 SceneStack 组合同一场景的 base+addon 两个槽位，经 `pipeline.render_scene` 渲染 64×48 帧：两次 hash 一致，卸载 addon 后 hash 改变，重新加载恢复同一 hash；5/5（解释器 + native 5/0/0）。
- **Web 纹理上传换代与运行中替换**：`web/texture_runtime.mjs` 管理 GPU 纹理 latest-wins 异步上传、过期/旧纹理销毁与失败保留；`web/player.mjs` 的更新回调和 `?watch=assets` 每 1s 轮询 `base.betex` 变化均经它替换纹理。`node --test web/texture_runtime.test.mjs` 3/3、`web/asset_cache.test.mjs` 3/3 与 `node --check` 通过。
- **真实 headless Chromium WebGL2 + WebGPU 读回**：`web/watch-refresh.test.mjs` 用本地 Playwright/Chromium 拦截 HTTP，初始白色 1×1 `base.betex` 渲染中心像素 `[255,255,255,255]`；切换服务字节为绿色后轮询自动重上传，`canvas.dataset.textureVersion` 从 `0` 变 `2`，WebGL2 与 WebGPU 中心像素均变为 `[0,255,0,255]`。同时 `web/browser-fallback.test.mjs` 通过：explicit/fallback=webgl2、strict 拒绝、preferred=webgpu。`tools/pack-web.ps1` 与 `web/serve-reload.mjs` 已加入 `asset_cache.mjs`、`texture_runtime.mjs`。
- **原生 Windows WGL 玩家真实 GPU 读回**：2026-12-18 实跑 `pwsh -NoProfile -File tools/windows/build.ps1 -OutDir build/player-probe-<id> -Version 0.4.0`（本机 WiX 7.0.1），`WGL renderer: NVIDIA GeForce RTX 2080 SUPER/PCIe/SSE2 4.6.0 NVIDIA 610.88`；probe 117 帧全部通过并落盘 `build/windows/native/frames.json`。覆盖 `active.betex` 热替换与非法纹理拒绝（含 magic/zero/oversize/truncated/trailing）、`texture-reset` 恢复 `base`、`texture-offline-restart` 与 `texture` 同 hash 且 `texture-animate-120` 变化、BE4 bundle 热更/回退/离线和独立 BE1/BE2/BE3 通道。新增同尺寸且恢复相同 mtime 的原子替换用例：`texture-same-size-a=C4371C8F43BF8BF1`、`texture-same-size-b=8D46195E832B170B`、`texture-same-size-restore=F574EF3816775F67`（等于 `texture`），依赖新文件标识（file ID）而非大小/时间戳检测替换；第二进程 `BE3 uploads=5`。
- **原生玩家接入通用 AssetManager 监听索引**：`src/WindowsPlayer.wang` 引入 `src/assets/Manager.wang`，C++ 宿主在 `active.bemesh`/`active.betex`/`active.beaudio`/`active.bepack` 候选成功到达 GPU（或清理）后调用 `windows_watch_observe`，由 `manager_watch`/`manager_poll` 维护路径索引、内容代次、`reloads` 与事件；退出时 probe 输出 `BE6 watched=... reloads=... events=...`。2026-12-18 实跑 WGL（RTX 2080 SUPER, `BE6 watched=3 reloads=3 events=3`）与 D3D12（`D3D12 renderer: NVIDIA GeForce RTX 2080 SUPER hardware=1 featureLevel=12_0`，同 `BE6 watched=3 reloads=3 events=3`）各 117 帧 probe 全部通过，MSI 构建成功。

## 边界

- 纯 Wang 模块不读墙钟、不起线程；异步完成由宿主（Web fetch、原生 I/O 线程、Editor 任务）调用完成函数驱动。
- `manager_poll` 需要宿主提供文件存在性/大小/时间戳/内容哈希；Wang 核心没有内置 OS 事件 watcher，Editor 用 Win32 文件读取与 `texture.refresh` 轮询，Web 用 `pollWatches` 拉取，原生 Windows 玩家由 C++ 宿主逐帧 `poll` 文件标识/大小/mtime；这些都还不是 `ReadDirectoryChangesW`/inotify 事件适配器。
- 原生 Windows 玩家已验证 `active.betex`/`active.bemesh`/`active.beaudio`/`active.bepack` 热替换、GPU 上传/像素读回，并把成功提交的元数据接入 `AssetManager` 监听索引与事件（`BE6`）。玩家仍消费烘焙后的 `.betex`/BE2/BE4，不直接解码 PNG；尚未消费通用异步请求队列（`manager_request_async`/`next_request` 仅由 Web/Editor 宿主驱动），也没有网络抓取。Web 玩家已用异步缓存取资源并验证 WebGL2/WebGPU 像素读回；Android、真实公网 CDN、断网重试与 OS 事件 watcher 适配未验证。
- SceneStack 已进入软件渲染管线测试；Editor 场景视图/Play 多场景 UI、原生玩家渲染循环直接消费 SceneStack 尚未接线，标记为后续专项。
- 测试只覆盖解释器与 native AOT 的纯逻辑及 Node 模拟 fetch；不把模拟网络当成真实 CDN 或真机验证。

## 验证（2026-12-18）

```text
pwsh -NoProfile -File ./tools/be.ps1 test asset_manager texture_asset -> {"ok":true,"targets":["asset_manager","texture_asset"],"vm":19,"native":19}（asset_manager 8/8、texture_asset 11/11，含同 stamp/同大小仅内容哈希变化）
pwsh -NoProfile -File tools/windows/build.ps1 -OutDir build/player-probe-<id> -Version 0.4.0 -> probe 117 readbacks；WGL RTX 2080 SUPER；texture-same-size-a/b/restore 与 BE4 断言通过；BE6 watched=3 reloads=3 events=3
pwsh -NoProfile -File tools/windows/build.ps1 -OutDir build/player-probe-<id> -Version 0.4.0 -GraphicsBackend d3d12 -> probe 117 readbacks；D3D12 hardware=1 featureLevel=12_0；BE6 watched=3 reloads=3 events=3
wang test tests/SceneStack.test.wang -j 1 -> 5 passed, 0 skipped, 0 failed
wang test tests/SceneStack.test.wang -j 1 --native -> 5 passed, 0 failed, 0 unsupported
node --test web/asset_cache.test.mjs -> tests 3 / pass 3 / fail 0
node --test web/texture_runtime.test.mjs -> tests 3 / pass 3 / fail 0
node --check web/player.mjs / web/asset_cache.mjs / web/texture_runtime.mjs -> ok
PLAYWRIGHT_CORE=<playwright-core> node web/browser-fallback.test.mjs -> {"explicit":"webgl2","fallback":"webgl2","strict":"rejected","preferred":"webgpu"}
PLAYWRIGHT_CORE=<playwright-core> node web/watch-refresh.test.mjs -> webgl2 [255,255,255,255]->[0,255,0,255] version 2；webgpu [255,255,255,255]->[0,255,0,255] version 2
回归：tests/Prefab.test.wang 11/11、tests/WorldStream.test.wang 21/21
```
