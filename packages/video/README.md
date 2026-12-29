# BlackEngine Video

## macOS 和 Web

macOS 在 AppKit 主线程导入 `src/ApplePlayer.wang`，用 `movie.Open(v.host.dc,"assets/intro.mp4",false,v.width,v.height)` 将 AVPlayerView 附加到 wang-gui 的 NSView。网络源显式传入 `true` 和公开 HTTP(S) MP4 地址。使用 `Play()`、`Pause()`、`Status()` 和 `Close()`。状态 0 表示加载中，1 表示就绪，2 表示加载失败。关闭窗口前释放视图。Web 设置与代码接口见[媒体说明](../../docs/agent-cli.md#项目图片光标和视频)。

## Windows x64

本包提供 Wang 解码库。通过 [Media Foundation Source Reader](https://learn.microsoft.com/en-us/windows/win32/medfound/processing-media-data-with-the-source-reader) 解码本地视频，输出引擎的 RGB `image.Image`。不依赖播放器窗口、浏览器或 FFmpeg 运行库。保留本包与引擎 `src/core` 的相对位置。

```toml
[dependencies]
video = { path = "../BlackEngine/packages/video" }
iv = { path = "../BlackEngine/packages/image-view" }
```

## 播放到图片

在工作目录内准备受信任的媒体，初始化一次并保存状态。下面是[验证程序](tests/Decode.wang)中的用法，`hud` 由应用提供。

```wang
const movie=video.Player("movies/intro.mp4");
if(movie.clip.error!=""){Panic(movie.clip.error);}
const shape=iv.View();
shape.circle=true;
```

每帧传入 UI 经过的微秒数。首帧可传 0。调用方决定暂停、循环及关闭时机。

```wang
if(!video.Advance(movie,dt_us)){Panic(movie.clip.error);}
if(movie.ready){Assert(iv.Draw(hud,movie.front,shape,16,16,160,160));}
if(movie.finished){Assert(video.Restart(movie));}
```

- `movie.paused=true` 保留当前画面，暂停期间不累计时间。结束时保留最后一帧。释放用 `video.Close(movie.clip)`，可以重复调用。打开、解码及关闭必须在同一线程。
- 软件播放器保留两个帧缓冲，限制 2073600 像素。以首帧时间为零点，按源时间戳推进，每次最多处理 4 帧，落后时允许继续传 0 追赶。读取 `serial` 判断画面是否改变，`position` 为当前显示位置。下一次更新会复用之前的图像，长期保存需复制。
- 逐帧 API 用 `Open(path)` 获取宽高，预分配同尺寸目标后调用 `Read(clip,dst)`。1 为新帧，0 为结尾，-1 为错误。原始 `pts_us` 可能从非零开始。单流最多 8388608 像素。`Seek(clip,us)` 请求定位，实际结果取决于关键帧。不要混用预读播放器与单帧接口。
- 接受相对路径 .mp4、.mov、.m4v 和 .wmv。需要系统媒体组件和对应解码器，媒体错误通过 `error` 获取。只加载受信任本地文件，路径检查不构成文件系统隔离。变分辨率流会停止并报错。同步解码可能阻塞，CPU RGB 转换和引擎列表会消耗内存。

## 本地验证

```powershell
pwsh -NoProfile -File ./packages/video/test.ps1 -Ffmpeg ffmpeg
```

测试需要本地带 lavfi 与 libx264 的 FFmpeg，仅在受管目录合成 96×64 的两种容器。检查 H.264 MP4 与 MOV 各 12 帧、方向与颜色、时间跨度、结尾、重定位、暂停、追帧和圆形显示。保存 `build/shots/video-frame.png` 与 `video-circle.png`。未验证其他编码、4K、硬件解码或实际帧率。Windows 解码器只输出视频帧。显式网络接口为 `video.OpenUrl(url)` 和 `video.PlayerUrl(url)`，使用 Media Foundation 读取公开 HTTP(S) MP4 地址。同步读取会阻塞，网络源应由专用线程负责打开、读取与释放。Windows 网络播放本版尚未实测。
