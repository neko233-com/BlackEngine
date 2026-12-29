# wang-redis

[English](README.md) | 简体中文

基于 Wang 原生 TCP API 的小型 RESP2 Redis 客户端。

独立库。native 解释器与 AOT 使用 `net.tcp_*`；Wasm 不得导入。

## 状态

RESP2 核心标记为 `implemented`：

- `connect(host, port)` 与 `connect_url("redis://host:port")`
- `PING`、`AUTH`、`SELECT`
- `GET`、`SET`、`SET ... EX`、`DEL`、`EXISTS`、`INCR`
- `HSET`、`HGET`
- `LPUSH`、`LRANGE`
- `PUBLISH`
- 流式应答读取器：简单字符串、错误、整数、bulk string、数组和 null
- 离线 `resp_encode` / `resp_decode` 辅助函数，用于测试和代理

未实现：RESP3、cluster redirect、Sentinel、Pub/Sub 接收循环、事务、Lua 脚本、二进制安全值（Wang 目前没有 `bytes` 类型）和连接池。客户端面向 ASCII/UTF-8；二进制 Redis 值需要未来的 `bytes` 值。

## 使用

```toml
[dependencies]
redis = { git = "https://github.com/neko233-com/wang-redis", tag = "v0.1.0" }
```

```wang
import redis;

fn main() {
    const client = redis.connect("127.0.0.1", 6379);
    io.println(client.ping());
    client.set("player:1", "Neko");
    io.println(client.get("player:1"));
    client.close();
}
```

## 测试

```powershell
wang test tests/test_redis.wang -j 4
wang run tests/smoke.wang
```
