## Context
Hub already uses WindowsGui and CREATE_NO_WINDOW; the Editor shortcut launches the Editor directly. Wang's app mode currently emits WindowsCui.
## Goals / Non-Goals
Prevent console allocation at process creation, not by hiding an existing terminal. Keep probe binaries and the shared Wang compiler unchanged.
## Decisions
Normalize the unsigned native executable only inside a fresh build folder before hashing, just as Hub does. Require the same helper in the two staged source rebuilds. Reject a non-GUI subsystem on verification. Test the real window without CreateNoWindow.
## Risks / Trade-offs
PowerShell GUI invocations that consume the exit status must wait for the process; use pipelines for CLI probes. Never patch a signed or installed file.
