# PackageManager（引擎资源 / 插件）

管理**运行期资源与编辑器扩展**的依赖。纯 Wang 实现；`git clone --depth 1 --branch <tag>` 经 `os.exec`（`sys.exec`）在**隐藏控制台窗口**派生（Windows `CREATE_NO_WINDOW`），clone 后 `git rev-parse HEAD` 取 commit 回写锁文件。Wang 模块同时维护清单、锁文件、同名冲突判定与路径 / clone 规格。

## 两套依赖系统（硬口径，不允许并存）

| 清单 | 管什么 | 时机 |
|---|---|---|
| `wang.toml` `[dependencies]` | 语言库（编译期 Wang 库） | 编译 / 解释器装载 |
| `Packages/manifest.json` | 引擎资源 / 插件（运行期 + 编辑器扩展） | 编辑器安装、打包随附 |

两边**同名依赖必须报错**：读两边清单做集合交集，交集非空即失败，报出冲突名与两边来源。不允许出现"同一个名字既被当语言库又被当引擎包"。

## 清单文件

### `Packages/manifest.json`（依赖名 → `{ git, tag }`）

```json
{
  "packages": {
    "wang-ui": {
      "git": "https://github.com/neko233-com/wang-ui.git",
      "tag": "v1.0.0"
    },
    "ctrl": {
      "git": "git@github.com:neko233-com/ctrl.git",
      "tag": ""
    }
  }
}
```

- 仓库名取 git url 末段：去 `.git` 后缀、去尾斜杠、取最后一段。`https://github.com/x/y.git` → `y`；`git@github.com:x/z.git` → `z`。
- `tag` 为空串表示跟默认分支，commit 由锁文件记录。

### `Packages/packages-lock.json`（锁 commit hash）

```json
{
  "packages": {
    "wang-ui": {
      "git": "https://github.com/neko233-com/wang-ui.git",
      "tag": "v1.0.0",
      "commit": "9f2c7a1b4d6e8f0a1c2d3e4f5a6b7c8d9e0f1a2b"
    },
    "ctrl": {
      "git": "git@github.com:neko233-com/ctrl.git",
      "tag": "",
      "commit": ""
    }
  }
}
```

- 有 tag：`commit` 记录该 tag 指向的具体 hash，保证可复装。
- 无 tag（默认分支）：`commit` 先留空串，clone 后回写默认分支 HEAD commit；未回写前锁条目 commit 为空。

## 安装与缓存路径

- 安装目录：`Assets/Plugins/<name>`，仓库名即目录名。**重名冲突必须报错，不许静默覆盖**。
- 缓存目录：`Packages/.cache/<name>`，同名 repo 复用缓存；`be package cache --clean` 清空整个缓存根。

## 命令

经 `tools/be.ps1` 转发：

```
be package add <url> [--tag vX.Y.Z]
be package remove <name>
be package update <name> --tag vX.Y.Z
be package list
be package cache --clean
```

- 内部 clone：`git clone --depth 1 [--branch <tag>] <url> <cache>`；无 tag 用默认分支，clone 后回写 HEAD commit。
- 子进程经 `os.exec` 派生，**隐藏控制台窗口**，不弹前台 cmd。
- 缓存复用：同名 repo 已在 `Packages/.cache/<name>` 时不重复 clone，直接读 HEAD commit。
- 幂等：连续两次 `add` 同一 `url` + `tag`，第二次不报错、不改锁 commit；`url` / `tag` 变化则按重名冲突拒绝，先 `remove`。
- 失败清理：tag 不存在 / 权限 / 网络失败返回明确错误文本、退出非 0，半成品缓存目录删除，不留残骸。
- 实测（本地临时 git 仓，不走外网）：首装 `reused=false`、二次 `reused=true`，commit 两次一致；坏 tag 用例失败并清目录。

## 冲突报错原文

### 1. 包名重名（manifest 内已存在同名条目）

重复 `add` 一个已存在的名字，原条目保留、不覆盖：

```
package name conflict: `dup` already exists in manifest; remove it first
```

### 2. 与 `wang.toml` 语言库同名

引擎包名命中 `wang.toml [dependencies]` 依赖名，直接拒绝安装（CLI 层）：

```
conflict: `shared-lib` is both a wang.toml language dependency and an engine package; split the systems or rename one
```

模块层信封（`cross_conflicts`）对应错误文本：

```
name `shared-lib` is declared both as a wang.toml language dependency and an engine package; split the two systems or rename one
```

## 禁止 submodule

- 不写 `.gitmodules`，不调 `git submodule add`。
- 引擎包以浅克隆落盘到 `Assets/Plugins/<name>`，与主仓 git 历史解耦。

## 边界（`[planned]` / 未完成）

- **进程派生宿主**：`sys.exec` 目前只在解释器宿主实现；AOT native 与 wasm 宿主调用会显式报未实现（`AOT does not support builtin sys.exec yet`）。native 打包随附插件链路尚未接。
- **native 锁文件删除**：AOT 侧 `json.remove` 只删顶层键，尚未递归处理 `"packages.<name>"` 这类点分嵌套路径；解释器下删除语义完整，native 套件对应用例暂记失败。
- 缓存到 `Assets/Plugins/<name>` 的实际拷贝（安装落盘）未做；当前清单记录安装路径，缓存工作树即来源。
- 依赖解析（版本范围、依赖的依赖、冲突版本求解）未做。
- 包签名 / 校验未做。
