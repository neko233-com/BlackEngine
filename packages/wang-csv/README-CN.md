# wang-csv

[English](README.md) | 简体中文

符合 RFC 4180 的 CSV 解析/序列化，支持带引号字段、CRLF 和 UTF-8 BOM 处理，以及按表头生成对象行。

- `ParseWith` / `StringifyWith` / `ParseObjectsWith`：可配置分隔符（CSV/TSV）、`DetectDelimiter` / `ParseAuto`，以及 `SelectColumns` 列投影；VM/native 8/8。
