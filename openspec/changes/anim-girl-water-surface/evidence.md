# 海面与角色验收

2026-12-22，macOS Apple M4。命令从 BlackEngine 根目录运行，按变化选择相关项。兄弟模板使用本机下载目录里的 AK-74M。资源与截图保存在模板的 build 下。

## 无窗口

```powershell
. ./scripts/guard.ps1
$w=Get-Wang
$test='packages/asset-library/tests/FbxCache.test.wang'
Invoke-BeProcess $w @('test',$test,'--strict') 60
Invoke-BeProcess $w @('test',$test,'--strict','--native') 60
$entry='../BlackEngine-template-AnimGirl/run.ps1'
pwsh -NoProfile -File $entry -Mode cache
pwsh -NoProfile -File $entry -Mode water
pwsh -NoProfile -File $entry -Mode walk
pwsh -NoProfile -File $entry -Mode picking
pwsh -NoProfile -File $entry -Mode encounter
pwsh -NoProfile -File $entry -Mode materials
pwsh -NoProfile -File $entry -Mode bake
pwsh -NoProfile -File $entry -Mode build
```

- 资产库 FBX、缓存和流式小用例 VM/native 各 9 项通过，密集输入与分段探针通过。损坏缓存或同长度源变更会使缓存失效。[契约](../../../docs/interface-lock.md#2026-12-22-原生-fbx-角色)。
- 本地 20,455,196 字节角色读取对比，完整读取 2363.820 ms，投影与重建 1878.175 ms，命中 814.838、821.973 ms。缓存 31,192,216 字节。网格、材质、关节、权重、绑定和 121 帧矩阵逐位一致。未清 OS 磁盘缓存，未计 GUI、纹理上传和着色器编译。
- 相机、Studio、拾取、步态、水面 VM/native 均通过。144 tick 四向移动共 8 次触水，支撑鞋底最大误差约 6.47 mm，16 次移动中拾取正确。另一条 480 tick 回放记录 9 次水珠接触、4 次落脚，终态飞溅和湿痕均清空，VM 和 AOT 累积值 1097432960。
- 250 条射线有 108 次命中，包围盒与暴力测试逐条一致。原有近景手套击掌分支仍可达。

## 原生验证

```powershell
pwsh -NoProfile -File ../BlackEngine-template-AnimGirl/run.ps1 -Mode verify -Language zh-CN
pwsh -NoProfile -File ../BlackEngine-template-AnimGirl/run.ps1 -Mode readback
```

1920×1080 客户区 6 张 PNG 均非黑。全身、特写、对白、飞溅、材质细节及行走 CRC 分别为 4246516323、148565797、3191827382、1433205769、443303055、3857938245。水面像素 (1184,970) 触发 80 粒，固定动画和相机对比，飞溅、波纹、湿痕分别有 4272、28226、1357 个像素红通道差值超过 15、10、5。脸部使用独立明暗、局部嘴线和腮红，身体和丝袜单独着色。

预热 24 帧后采 120 帧，单角色开后处理、行走带飞溅、近景演出整帧 P95 分别为 14.928、14.245、15.705 ms。单角色和演出各有 1 帧超过 16.67 ms。呈现等待计入整帧，未测独立 GPU 时间。以程序输入验证，未测实体键鼠、长时间运行或其他平台。水滴用近似腿部碰撞与材质轨迹，未做逐面液体动力学。
