# wang-kafka

English | [简体中文](README-CN.md)

Kafka wire codec: big-endian primitives, zigzag varint, CRC32C, framed requests (ApiVersions, Metadata, Produce, Fetch), record batch v2 with single record, and response header decoding. Plus persistent plaintext `KafkaClient` (Connect/ApiVersions/Metadata/Produce/Fetch/Close) without TLS/SASL/consumer groups.
