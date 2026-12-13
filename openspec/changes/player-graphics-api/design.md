## Decisions
Keep the selection in the workspace settings view. Never infer a backend from project files. Only fixed values may leave the host through the existing action allowlist. Check/Test/Replay and software demo builds have no graphics flag.

One embedded session captures its API at build start. Verify the backend, application and executable together through the trusted engine while holding the existing file lock. Keep the lock for the lifetime of both players including slot restarts. Never launch a stale executable after a failed build or retry with another backend.
