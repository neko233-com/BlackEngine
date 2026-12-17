## 1. Background checks
- [x] 1.1 Review unit files and build the dual-backend runner.
- [x] 1.2 Remove focus requests, gate drag probes and document the workflow.
- [x] 1.3 Run only no-window regression and refusal checks.

## Local checks

- Default: 3 files, interpreter/native 32/32; full: 65 files, 496/496. Zero skips, failures and unsupported files.
- Nine guarded PowerShell entry points refused missing authorization before setup. Eight Wang probe entry points checked without running. Manual confirmation and GUI behavior were not exercised.
