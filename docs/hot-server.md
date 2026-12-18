# 内置本地热更 / CDN 服务器

引擎自带 `tools/hot-server.mjs`（Node 22+，无第三方依赖）和 `tools/hot-server.ps1`，用于本地验证 BE4/BE1 签名热更、小游戏远程 CDN、CORS/MIME/缓存与 HTTPS。`tools/be.ps1 serve` 与 `tools/be-cli.ps1 serve` 可直接调用。旧 `tools/serve-feed.ps1` 保持不变，现有热更脚本与测试不受影响。

## 快速使用

```powershell
# 只验证签名热更 feed（等同于 serve-feed 的安全边界，支持 HTTPS）
pwsh -NoProfile -File ./tools/be.ps1 serve -Root build/feed -Mode feed -Port 6570

# 托管当前项目约定目录 <项目>/.local-cdn-server（自动创建）
pwsh -NoProfile -File ./tools/be.ps1 serve -Project <项目> -Port 6570

# 一个进程同时挂热更和 CDN
pwsh -NoProfile -File ./tools/be.ps1 serve `
  -Mount feed:/updates=build/feed `
  -Mount cdn:/cdn=build/wechat-xxx/remote `
  -Port 6570
# http://127.0.0.1:6570/updates/bundle.txt
# http://127.0.0.1:6570/cdn/assets/sprites.png

# 直接使用 PowerShell 封装 / HTTPS
pwsh -NoProfile -File ./tools/hot-server.ps1 -Project <项目> -Mode cdn -Port 6570
pwsh -NoProfile -File ./tools/hot-server.ps1 -Root build/feed -Mode feed -Port 6570 `
  -Certificate cert.pem -PrivateKeyFile key.pem
```

启动后首行固定输出 `Hot server ready: <http|https>://127.0.0.1:<port>/`，随后列出挂载点与物理目录。`Ctrl+C` 退出；`-OwnerPid <pid>` 在父进程退出时自动关闭。

## 模式

| 模式 | 行为 |
| --- | --- |
| `auto`（默认） | 命中热更白名单按 `feed` 返回，其余常见资源后缀按 `cdn` 处理 |
| `feed` | 与 `serve-feed` 相同白名单（`bundle/manifest/texture/scene/audio.txt`、64 位十六进制 `.becat/.bechunk/.bemesh/.betex/.beaudio/.rgb`）；仅 GET；`application/octet-stream`、`no-store`、无 CORS |
| `cdn` | GET/HEAD/OPTIONS；资源后缀白名单（png/jpg/jpeg/webp/gif/bin/wav/ogg/mp3/m4a/json/txt）；正确 MIME、`Access-Control-Allow-Origin: *`、ETag/304；默认 `no-store`，可用 `-MaxAge` 模拟 CDN 缓存 |
| `static` | GET/HEAD/OPTIONS；目录内任意非隐藏常规文件；需显式指定 |

## 参数

| PowerShell | Node 参数 | 默认 | 说明 |
| --- | --- | --- | --- |
| `-Project` | `--project` | — | 项目根目录；自动使用其 `.local-cdn-server/`（不存在则创建）并挂到 `/`（未传 `-Mount` 时） |
| `-Root` / `-Directory` | `--root` | — | 挂到 `/` 的物理目录 |
| `-Mount`（可重复） | `--mount` | — | `[mode:]PREFIX=DIR`，例如 `feed:/updates=build/feed`、`cdn:/cdn=out/remote` |
| `-Mode` | `--mode` | `auto` | `auto` / `feed` / `cdn` / `static` |
| `-Port` | `--port` | `6570` | 1024..65535（Node API 支持 0 自动端口） |
| `-Bind` | `--host` | `127.0.0.1` | 默认仅回环；非回环必须显式 `-AllowLan`/`--allow-lan` 并打印警告 |
| `-Certificate`、`-PrivateKeyFile` | `--cert`、`--key` | — | 同时提供则启用 HTTPS，缺一拒绝 |
| `-MaxAge` | `--max-age` | `0` | 仅 `cdn`/`static`；`0` 输出 `no-store`，大于 0 输出 `public, max-age=N` 并支持 `If-None-Match` 304 |
| `-AllowLan`、`-Quiet`、`-OwnerPid` | `--allow-lan`、`--quiet`、`--owner` | 关闭/0 | 允许非回环、关闭请求日志、父进程退出监控 |

## 安全边界

- 挂载目录必须是物理目录，拒绝链接根目录；请求文件逐个校验真实路径必须位于挂载目录内。
- 拒绝符号链接/硬链接（`nlink != 1`）、隐藏文件与目录、`.`/`..`、编码穿越路径；不列目录。
- 单文件最大 64 MiB；打开后再次核对 dev/ino/nlink/size，降低 TOCTOU 风险。
- 默认只监听回环地址；不返回签名私钥或其它目录内容，仅暴露显式挂载的目录。
- 请求日志输出 `方法 路径 状态 字节数`，便于排查 CDN 404、路径改写和缓存命中。

## 小游戏一键本地 CDN 验证

`minigame.settings.json` 的平台配置新增 `devServer` 开关，或在导出命令直接加 `-Serve`：

```json
{
  "wechat": {
    "remote": {"baseUrl": "https://cdn.example.com/game"},
    "devServer": {"enabled": true, "port": 6570}
  }
}
```

```powershell
pwsh -NoProfile -File tools/mini-game.ps1 -Project <项目> -Platform wechat -Serve -ServePort 6570
```

行为：

- 要求该平台已配置 `remote`，否则导出前直接报错。
- 导出时把 `config.remote.baseUrl` 改写为 `http://127.0.0.1:<port>`、`cache: false`，避免本地调试读到旧缓存；导出包内仍生成 `remote/` 目录。
- 导出后把 `<输出目录>/remote` 同步到 `<项目>/.local-cdn-server/`（保留 `.server.json` 等隐藏配置），并启动内置 CDN 服务器托管该目录；`Ctrl+C` 停止。
- 微信开发者工具中关闭“校验合法域名”即可联调；发布前把 `devServer` 设为 `false`/删除并保持 `remote.baseUrl` 为 HTTPS。
- 仅允许回环 HTTP 作为本地开发特例（`127.0.0.1`、`localhost`、`[::1]`）；其它 HTTP 域名仍被配置校验拒绝，真机/公网 CDN 必须 HTTPS。

## 编辑器内置服务器
- 编辑器右上角 `CDN` 按钮显示状态色：灰=停止、黄=启动中、绿=运行、红=失败，点击打开“本地 CDN 服务器”窗口。
- 窗口内可启动/停止、复制 URL 与根目录、修改端口（1024..65535）、切换模式（auto/cdn/feed/static）并查看日志；关闭编辑器会自动停止子进程。
- 配置保存在 `<项目>/.local-cdn-server/.server.json`（`{"format":"be.localcdn/1","port":6570,"mode":"auto"}`），下次打开自动恢复；默认端口 `6570`。

## 验证

```powershell
node --test tools/hot-server.test.mjs
node --test minigame/tests/settings.test.mjs minigame/tests/package.test.mjs minigame/tests/runtime.test.mjs
```

`tools/test-bundle.ps1`、`tools/android/verify-mumu-http.ps1` 继续使用原有 `serve-feed.ps1`，行为不变。
