# 移动端后处理与本地导出

可信的 Demo2D / Demo3D 玩法工程：在 Editor 的 **Project Settings → Post Processing** 保存，然后在 **Build Settings** 选择 Android 或 iOS。这里只构建本地包，不安装、上传或申请证书。

|格式|文件|使用限制|
|---|---|---|
|APK|blackengine-game.apk|Android，原生 Vulkan 1.0，arm64-v8a 和 x86_64，本地开发签名|
|AAB|blackengine-game.aab|同一渲染器；本地开发签名，不能当作 APK 直接安装|
|iOS|BlackEngine-iOS.zip|Metal + Swift + 原生玩法源码，含 project.yml，需在 Mac 上生成工程、编译和签名；不是 IPA|

命令行与编辑器走相同的导出检查。在引擎根目录，令 $project 指向可信工程：

```powershell
pwsh -NoProfile -File tools/export-mobile.ps1 -Project $project -Format apk
pwsh -NoProfile -File tools/export-mobile.ps1 -Project $project -Format aab
pwsh -NoProfile -File tools/export-mobile.ps1 -Project $project -Format ios
```

每次导出占一个工程内的新目录。检查归档身份、关键文件和可选着色器，再复核配置摘要并发布目录。失败时保留之前的输出。开发签名不保证跨次使用同一证书；正式分发另行管理签名和版本。

## 渲染

- 使用 [be.post/1](windows-post-volume.md) 的数值与顺序。对场景和粒子的合成结果做一次全屏 LDR 调色；不是 HDR、独立灯光或帧间效果。保存后须重新构建，不随热更包改变。Android A/B 预览两份配置需逐字节相同。
- Android 在 Vulkan 中将场景和粒子绘制到可采样图像，再通过全屏三角形输出调色结果。iOS 源码将主批和粒子写入一张可采样的 BGRA8 纹理，再输出到 drawable。均随表面尺寸变化重新分配，启用时额外颜色纹理约为宽 × 高 × 4 字节。
- 缺省或关闭时不带后处理着色器，不分配中间纹理，不增加绘制。关闭仍需配置合法。

## 复验

```powershell
pwsh -NoProfile -File tools/test-post-settings.ps1
pwsh -NoProfile -File tools/test-export-staging.ps1
pwsh -NoProfile -File tools/android/test-code-preview.ps1 -Build
pwsh -NoProfile -File tools/android/verify-mumu-post.ps1
pwsh -NoProfile -File tools/ios/test-post-volume.ps1
```

MuMu 0 必须空闲。测试用独立包、固定时钟、第 8 和 24 帧读回；检查缺省与关闭完全一致、启用后逐像素与 CPU 参考比较。以本次 build/android-post 下的 summary.json 和原始 RGBA 为准。探针只用于测试。模拟器不能替代物理手机。Windows 的 iOS 测试只验证源码导出；Mac 可另加 -RequireXcode 检查源码编译，不能替代签名和真机运行。
