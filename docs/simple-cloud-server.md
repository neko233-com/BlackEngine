# Simple Cloud Server

BlackEngine 内置纯 Wang 客户端包 `packages/BlackEngine-SimpleCloudServer`。它通过 HTTP 连接验证服，可用于游戏工程验证 KV 云存储、队伍、锁步输入和快照同步。客户端构建只依赖 BlackEngine 自带源码及当前 Wang Release。

验证服的源码、配置示例和 Jenkinsfile 位于同级官方仓库。[server-game-any](https://github.com/neko233-com/server-game-any)

```powershell
pwsh -NoProfile -File ./tools/be.ps1 cloud check
pwsh -NoProfile -File ./tools/be.ps1 cloud verify
pwsh -NoProfile -File ./tools/be.ps1 cloud run all
```

`check` 检查客户端。`verify` 需要本地兄弟仓 `server-game-any`，会构建服务器，在临时数据目录里启动及停止实例，并用 BlackEngine 原生客户端经网关联调。平常本地启动用 `run all`。验证网关时，用两个终端分别跑 `run game` 和 `run gateway`。默认以服务器仓库中的 YAML 为准。

在项目清单中把该包登记为 Wang 依赖，再导入包的 `src/Lib.wang`。客户端接受 IPv4 或 `localhost`，配置游戏命名空间和可选 Bearer token。用 `Get`、`GetVersion`、`Put`、`Delete`、`History` 操作 KV。用 `Room(client, "join", args)`、`Room(client, "input", args)` 等验证联机。操作结果用 `ok`、`status` 处理。写入使用预期版本，版本冲突可提示重新加载保存。

内置客户端默认使用 JSON。用 `ConnectWithCodec` 可选择 `json`、`bytemsg233` 或 `protobuf`。协议快照与客户端一起交付，`verify` 会检查它与服务器源码一致。每次请求都有期限，连接中断会以可处理错误返回。需要 HTTPS 或浏览器部署时，在验证服前接自己的 TLS 入口。
