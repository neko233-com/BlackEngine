# AnimGirl 射线、交互和大文件复验

2026-12-22，macOS Apple M4。模板位于引擎同级目录 BlackEngine-template-AnimGirl。以下命令从 BlackEngine 根目录运行，按改动选择。资源、缓存、截图不随引擎分发。

## 文件访问

```powershell
. ./scripts/guard.ps1
$w=Get-Wang
$test='packages/asset-library/tests/FbxStream.test.wang'
Invoke-BeProcess $w @('test',$test,'--strict') 60
Invoke-BeProcess $w @('test',$test,'--strict','--native') 60
$b=Invoke-BeBuildBin $w 'packages/asset-library/tests/FbxStreamProbe.wang' 'build/fbx-stream-probe' -ExtraArgs @('--backend','native','--no-plugins') -RequireOwnership
$lease=New-BeRunCache
Push-Location $lease.FullName
try { Invoke-BeProcess $b.Exe.FullName @() 60 } finally { Pop-Location; Close-BeRunCache $lease }
pwsh -NoProfile -File ../BlackEngine-template-AnimGirl/run.ps1 -Mode stream
```

- [流式入口](../../../packages/asset-library/src/FbxStream.wang) 的 3 项 VM/native 用例均通过。以放在模拟 100 GiB 文件末尾的 82 字节子树验证 64 位绝对偏移。验证超过 4 GiB 的属性跳读、512 MiB 窗口边界、溢出和损坏头部。
- 原生物理测试使用 binary 7400 的 70,091 字节文件和 7500 的 70,139 字节文件，跨 64 KiB 页。真实 20,455,196 字节 AK-74M 有 14,565 个对象，按目录选中并解码 81,075 字节的单网格。
- 原有 FBX 小用例 VM/native 各 4 项通过，密集数组上限回归通过。没有创建或测试实际 100 GiB 文件。文件寻址容量和一次性内存解码容量分开，见[接口](../../../docs/interface-lock.md#2026-12-22-原生-fbx-角色)。未验证任意跨段蒙皮重组或 100 GiB 场景渲染。

## 模板

```powershell
$entry='../BlackEngine-template-AnimGirl/run.ps1'
pwsh -NoProfile -File $entry -Mode picking
pwsh -NoProfile -File $entry -Mode encounter
pwsh -NoProfile -File $entry -Mode bake
pwsh -NoProfile -File $entry -Mode build
pwsh -NoProfile -File $entry -Mode verify -Language zh-CN
pwsh -NoProfile -File $entry -Mode readback
```

- 无窗口覆盖相机、指针、布料、渲染目标、几何射线、交互与对白。主程序原生编译和所有权检查通过。250 条射线中 108 条命中，包围盒裁剪与逐面测试逐条一致，均值 11.54 → 2.99 ms。8 个部位，按几何面求交，未采透明度。第 6.95 秒的手套投影点 (1589.78, 688.65) 反向命中，触发击掌分支。
- 100,462 个角色三角形，32 个环境方向和 8 个主光方向，静态遮蔽计算 15,949 ms，缓存 CRC 2564777150。环境反射按镜头或灯光变化重新求交。角色用光栅化、烘焙遮蔽和落地投影，未测硬件光追或多次反弹路径追踪。
- 客户区 1920×1080。全身、特写、近景 PNG 读回 CRC 依次为 3332346825、2409699342、1407864987。单独打开角色网格射线可见性，红通道变化超过 4 的像素有 44,587 个。点击气泡红通道变化超过 15 的像素有 68,792 个。
- 每组预热 24 帧采样 120 帧，整帧 P95 单人关后处理 14.231 ms，开后处理 13.999 ms，五人 10.979 ms，移动演出 14.725 ms。五人共用几何与布料。镜头静止可复用背景，演出 144 帧重绘环境 137 次。帧间隔含 present 等待，不能推断独立 GPU 耗时或长期刷新率。实体键鼠、Windows 与 Linux 图形桌面未验证。
