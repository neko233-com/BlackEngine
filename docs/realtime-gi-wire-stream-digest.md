# BGI1 digest: bounded typed streaming

HashRequestBytes accepts only size 128..131648 and computes exact
SHA256 by existing typed Crypto.Sha256Begin, one direct
Sha256Append over caller-owned request bytes, exact accepted offset
and Sha256Finish. Failure aborts the held stream where applicable and
returns empty. No full request hex encoding or duplicate full byte
buffer is produced by the Wang helper. Structural request admission
remains separate; a hash is not proof of valid geometry or GPU work.

CpuReference now hashes after structural and output-budget preflight,
before allocating Volume or running the solver. A digest failure
returns explicit DigestUnavailable and empty output. ValidResult
fails closed under digest failure; existing structural-only guarantee
and occupied-cell check unchanged. Exact prior independent golden
BGI1 e41f1d40... and BGR1 9be46eb0... remain identical; all three
prior wire cases retained. Additional actual test exhausts exactly
64 tiny held SHA streams, confirms no output and false validation,
aborts every held context, then exact golden recovery. Native and
WBC receive identical bounded input, no provider/timing claim.

## Controlled actual Wang 1.0.11 Mac ARM64

Exact official compiler SHA256 `da1e03b7ec26f5a51114ba8cb23aaad987791f16a361fcdc2c4cd2a0422f9f9b`. Strict ownership diagnostics empty; 4 exact cases pass independently in source VM, WBC and stock0 native (no unsupported). Raw stdout SHA256:
- strict: `a0f27ea6aaa52de94f54ec77311e269cd2321b583c7f6f8aba717479ca06245a`
- vm: `0b46335cc8e89a6d7b53e5e91949893064e5f62265a2cb9f7ed9464dca637710`
- wbc: `9e25a000f314ef8ce941db7b607f061c25e12fad4c3166d4772a4d3c1a467fd9`
- native: `119fe199c23f42130f24b0d2f23af08a59ab5c97ab904afc887829100025a8ba`
