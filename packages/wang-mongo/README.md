# wang-mongo

BSON encoder/decoder and MongoDB OP_MSG (opcode 2013) plaintext TCP client in pure Wang.

- `Node` document tree: `NewDoc`, `SetString/Int32/Int64/Double/Bool/Null/BinaryHex/Oid/Date/Doc`, `NewArray`, `PushDoc/String/...`, `Find/Get*`.
- BSON codec: document/array, double, string (UTF-8), binary, ObjectId, bool, UTC datetime, null, int32, int64; recursive decode.
- `Client`: `Connect`, `Ping`, `Hello`, `Insert`, `Find`, `Count`, `DeleteOne`, `Close`; adds `$db`, sends OP_MSG body section and validates `ok`.
- Excludes TLS, SCRAM/SASL auth, OP_QUERY legacy protocol, document sequence responses, update/aggregation/cursors beyond firstBatch.
- Includes loopback OP_MSG mock test and optional Kiri MongoDB integration (`WANG_MONGO_PORT`, default 17017).
