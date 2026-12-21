# wang-pg

[English](README.md) | 简体中文

PostgreSQL 线协议编解码：startup/query/password 帧、SCRAM-SHA-256 客户端（已用 RFC 7677 向量验证）、简单查询文本结果解码（RowDescription/DataRow/CommandComplete/ErrorResponse/ReadyForQuery）。不支持 TLS、扩展协议，也不含 socket 客户端。
