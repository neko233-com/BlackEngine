# 加密资源包与流式读取

使用 Node 24 和 pwsh 7.7。先准备只含待发布文件的目录。不要把整个项目放进去，所有普通文件都会被打包。密钥由外部密钥管理服务提供，为 32 字节随机二进制数据。密钥和输出放在输入目录之外。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 assetbundle pack ./cooked ./level.assetbundle $env:BE_KEY_PATH
pwsh -NoProfile -File ./tools/be.ps1 assetbundle list ./level.assetbundle $env:BE_KEY_PATH
pwsh -NoProfile -File ./tools/be.ps1 assetbundle read ./level.assetbundle music/intro.ogg ./intro.ogg $env:BE_KEY_PATH
```

父目录需存在，目标必须是新文件。CLI 用同目录临时文件和硬链接发布完整输出，需要文件系统支持。提取时临时文件含明文，应使用受限目录。输入拒绝链接。构建成功返回文件数、原始字节、包字节、块数和实际采用压缩的块数。文件名与目录也加密，包长度仍可见。

## 下载与播放

Web 导出带有独立模块，可在资源工作线程按需导入。部署需要支持 HTTPS 和精确的 HTTP Range，跨域时暴露 Content-Range，关闭整包二次压缩。下例从可信版本清单取得 URL 和长度。运行时从授权渠道取得解密密钥，避免把密钥放进脚本、项目或日志。

```js
import {httpBundle, openBundle} from "./assetbundle.mjs";
const source = httpBundle(release.url, release.bytes);
const bundle = await openBundle(keyBytes, source, signal);
for await (const bytes of bundle.stream("music/intro.ogg", {from, to, signal})) {
  await decoder.write(bytes);
}
```

区间为左闭右开。打开包读取最后 40 字节和最多 8 MiB 加认证标签的加密目录，随后按消费速度请求相交块。取消用 AbortSignal。空区间不取块。媒体分段边界由解码器决定。服务器返回整包、错误范围或截断数据均失败。已交付的早期块只保证各自通过认证，消费者需要整文件原子更新时先暂存再提交。

## 格式与密钥

BAB1 按 256 KiB 分块，逐块尝试 gzip。压缩结果更小才采用，随后调用 Web Crypto AES-256-GCM。每包生成 32 字节随机盐，用 HKDF-SHA256 从主密钥派生包密钥。96 位 IV 的末 32 位是大端块序号，从 1 开始，0 保留给目录。每块附 16 字节标签。上限 65,536 个文件、524,288 块。重新打包会改变密文，增量更新宜将稳定资源拆成独立包。

认证加密不能阻止持钥客户端提取或伪造资源，也不能独立阻止旧包回放。发布仍需外部签名、版本绑定和回滚保护。现有 [BE4 签名热更新](bundles.md) 不会自动切换到该格式。原生移动播放器、微信和游戏音视频解码器尚未自动挂载该模块。

## Wang 加密归档

`bundle.openWang(id, {recipient, epoch, openEncrypted, signal})` 接受 Wang publisher encrypted v1 外层封装。调用方提供 16 字节非零接收方、正整数密钥代次和可信宿主的 openEncrypted 回调。模块检查版本、大小、接收方和代次，逐块认证后原样交给宿主。宿主负责内层认证、发行者签名、受众和回滚策略。拒绝结果原样传递，模块不会执行任何脚本。普通 .wanglib 可作为二进制资源存取，无法当作加密快照直接激活。当前只测了宿主交接与拒绝路径，尚未实测 Wang 宿主成功解密。

## 增量验证

```powershell
. ./scripts/guard.ps1
Invoke-BeProcess (Get-Command node.exe).Source @('--test','web/assetbundle.test.mjs','tools/assetbundle.test.mjs') 30
```
