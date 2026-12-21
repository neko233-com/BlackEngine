# wang-qcp

English | [简体中文](README-CN.md)

QCP packet frame codec: version/kind/priority/flags, seq_id (u64), path_id (u32), payload, CRC32 IEEE, plus plaintext UDP transport and a bounded stop-and-wait ARQ session with ACK, dedupe, retransmit and expiry. No congestion control or fragmentation.
