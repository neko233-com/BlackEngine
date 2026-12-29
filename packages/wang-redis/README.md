# wang-redis

English | [简体中文](README-CN.md)

A small RESP2 Redis client built on Wang's native TCP API.

Independent library. Native interpreter and AOT use `net.tcp_*`; Wasm must not
import it.

## Status

`implemented` for the RESP2 core:

- `connect(host, port)` and `connect_url("redis://host:port")`
- `PING`, `AUTH`, `SELECT`
- `GET`, `SET`, `SET ... EX`, `DEL`, `EXISTS`, `INCR`
- `HSET`, `HGET`
- `LPUSH`, `LRANGE`
- `PUBLISH`
- Streaming reply reader for simple strings, errors, integers, bulk strings,
  arrays, and nulls
- Offline `resp_encode` / `resp_decode` helpers for tests and proxies

Not implemented: RESP3, cluster redirects, Sentinel, Pub/Sub receive loops,
transactions, Lua scripts, binary-safe values (Wang currently has no `bytes`
type), and connection pooling. The client is ASCII/UTF-8 oriented; binary Redis
values need the future `bytes` value.

## Use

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

## Test

```powershell
wang test tests/test_redis.wang -j 4
wang run tests/smoke.wang
```
