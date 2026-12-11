# SpriteLighting（2D 精灵光照）

对标 Unity 2D 光照但**无历史包袱**：显式绘制顺序、显式光源、显式颜色空间、整数定点；无隐藏材质/Z/管线状态。

## 接口

`SceneNew / AddSprite / AddPointLight / AddDirectional / Render`。

## 已验证

- 点光 + 1 sprite：lit>0、pixels 统计、hash 双跑一致、frame_hash != 0。
- ambient-only：lit=0；非法尺寸/负 ambient 显式拒绝。
- 双端：`wang test tests/sprite_lighting.test.wang -j 1` 与 `--native` 均 2/2。

## 边界

`[planned]` 法线贴图、阴影投射体、2D 全局光 / 真实 sprite atlas；`[blocked]` GPU 通道。
