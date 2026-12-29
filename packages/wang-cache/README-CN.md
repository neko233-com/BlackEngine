# wang-cache

[English](README.md) | 简体中文

面向 Wang 游戏后端、工具与测试的小型进程内 TTL 缓存。

它不是 Redis，没有跨进程锁或持久化。`NewBounded(n)` 增加确定性 LRU 淘汰（优先回收过期项且不计入淘汰次数；支持 `SetManualNow` 手动时钟）；`NewCache()` 仍是无界缓存。需要共享缓存时使用 `wang-redis`。

## 状态

`implemented`：`set`、`set_forever`、`get`、`has`、`delete`、`purge_expired`、`size`、`hits`、`misses`、`clear`。

## 使用

```toml
[dependencies]
cache = { git = "https://github.com/neko233-com/wang-cache", tag = "v0.1.0" }
```

```wang
import cache;

fn main() {
    const c = cache.new_cache();
    c.set("player:1", "Neko", 60000);
    io.println(c.get("player:1"));
    io.println(c.size());
}
```

## 测试

```powershell
wang test tests/test_cache.wang -j 4
wang run tests/smoke.wang
```

- 2026-12-19：扩展 API 与 VM/native 测试。
