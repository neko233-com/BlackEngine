# wang-mysql

[English](README.md) | 简体中文

MySQL SQL 构造器与协议基础设施。

本仓库明确标记为 **partial**。在 Wang 提供二进制安全的 `bytes` 值之前，不宣称提供完整线协议客户端；`net.tcp_recv` 目前返回有损 UTF-8 文本，无法安全表示 MySQL 包负载。

## 当前可用

- `escape_string`、`quote_string`、`quote_identifier`（点分标识符）
- `SELECT` 构造器：列、`WHERE`、`ORDER BY`、`LIMIT`、`OFFSET`
- `INSERT`、`UPDATE`、`DELETE` 构造器；无 `WHERE` 的 `DELETE` 会被拒绝
- `MySqlConfig` DSN 值对象
- 确定性 SQL 输出，适合日志和测试
- SQL 构造器通过解释器与 AOT 冒烟测试；线协议客户端尚不存在

## 状态：partial

未实现：

- MySQL 握手和 `mysql_native_password`（支持空/非空密码与 AuthSwitch）；不支持 `caching_sha2_password`
- 二进制协议包和预处理语句
- 结果集解码、事务、连接池
- TLS

这些能力需要一等公民 `bytes` 值（或原生宿主扩展），以保留 NUL 字节和非法 UTF-8。SQL 构造器不会伪装成客户端。

## 使用

```toml
[dependencies]
mysql = { git = "https://github.com/neko233-com/wang-mysql", tag = "v0.1.0-alpha.1" }
```

```wang
import mysql;

fn main() {
    const query = mysql.select("game.player", ["id", "name"]);
    query.where("level >= 10");
    query.order_by("id", "DESC");
    query.limit(20);
    io.println(query.build());
}
```

## 测试

```powershell
wang test tests/test_mysql.wang -j 4
wang run tests/smoke.wang
wang build --target native tests/smoke.wang -o build/aot-mysql
build/aot-mysql/smoke.exe
```

最后两条命令验证 AOT 下的 SQL 构造器，不涉及网络连接。
