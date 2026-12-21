# wang-qcp

[English](README.md) | 简体中文

QCP 包帧编解码：version/kind/priority/flags、seq_id（u64）、path_id（u32）、payload、CRC32 IEEE，外加明文 UDP 传输，以及带 ACK、去重、重传和过期机制的有界停等 ARQ 会话。不包含拥塞控制或分片。
