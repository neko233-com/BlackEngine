# wang-kafka

[English](README.md) | 简体中文

Kafka 线协议编解码：大端基础类型、zigzag varint、CRC32C、带帧请求（ApiVersions、Metadata、Produce、Fetch）、单记录 record batch v2 以及响应头解码。另含持久化明文 `KafkaClient`（Connect/ApiVersions/Metadata/Produce/Fetch/Close），不支持 TLS、SASL 或 consumer group。
