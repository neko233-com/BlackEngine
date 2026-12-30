# Current scoped PowerShell compiler guard

This source consumer resolves only the qualified Wang 1.0.11 compiler target
from the current scoped receipt and checksum records. Compiler and required
host-library bytes are checked before compiler invocation. Unknown/unqualified
targets and inert or wrong compiler paths are refused; no fallback to an old
installed runtime. Historical full bundle records are unchanged and current
bundle initialization requires current full authority before bootstrap.

The focused regression accepts an exact official compiler path supplied via
`-VerifiedCompiler PATH` or WANG_EXE; no fake executable is admitted. It
retains demo, authoring, editor and cross-compiler *routing* checks without
executing cross compilers or installing runtimes. Actual Apple ARM64 proof
includes one exact `--version` execution, copied exact payloads, wrong compiler,
wrong host, unknown target key, invalid explicit path and historical full
refusals. Unsupported native hosts validate refusal, not successful readiness.
No editor graph, installed full distribution, device/browser or cross-runtime
qualification is implied.

Actual focused test SHA-256: 1d2a6b8dd0620d4c8c94b44818d36b5b33e80efd6d1f42cce0e191093043fc0d
