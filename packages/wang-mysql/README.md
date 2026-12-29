# wang-mysql

English | [简体中文](README-CN.md)

MySQL SQL builders and protocol groundwork for Wang.

This repository is intentionally marked **partial**. The wire client is not
claimed until Wang has a binary-safe `bytes` value; `net.tcp_recv` currently
returns UTF-8 lossy text and cannot represent MySQL packet payloads safely.

## What works today

- `escape_string`, `quote_string`, `quote_identifier` (dotted identifiers)
- `SELECT` builder: columns, `WHERE`, `ORDER BY`, `LIMIT`, `OFFSET`
- `INSERT`, `UPDATE`, `DELETE` builders; `DELETE` without `WHERE` is refused
- `MySqlConfig` DSN value object
- Deterministic SQL output suitable for logging and tests
- SQL builders pass both the interpreter and AOT smoke; the wire client does not exist yet

## Status: partial

Not implemented:

- MySQL handshake and `mysql_native_password` (empty and non-empty passwords, AuthSwitch supported); `caching_sha2_password` is not supported
- Binary protocol packets and prepared statements
- Result-set decoding, transactions, connection pooling
- TLS

Those require a first-class `bytes` value (or a native host extension) so that
NUL bytes and invalid UTF-8 are preserved. The SQL builders do not pretend to
be a client.

## Use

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

## Test

```powershell
wang test tests/test_mysql.wang -j 4
wang run tests/smoke.wang
wang build --target native tests/smoke.wang -o build/aot-mysql
build/aot-mysql/smoke.exe
```

The last two commands verify the SQL builders under AOT; they do not exercise a
network connection.
