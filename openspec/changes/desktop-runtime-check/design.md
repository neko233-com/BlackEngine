## Context

The native GUI uses OS framework and dynamic library entry points. A graphics SDK does not replace a missing driver or a missing display session.

## Decisions

- Keep dependency groups and current GL checks in Wang. The build host verifies the existing GUI checkout. The diagnostic executable does not invoke Git, a compiler or package resolution. Linux preflight may connect to the user's configured X display.
- Distinguish system entry points from Linux text and image dependencies that require a deployment decision. Use fixed library names. For each optional check, acquire a temporary reference, query the export and close the reference before returning. A missing dependency must reach the report. The mandatory Wang resolver may terminate on a missing export, so use it for platform loader primitives and required entry points only.
- On Windows, restrict temporary DLL loads to the system directory. For context procedures, check the OpenGL module before querying the driver with `wglGetProcAddress` and reject invalid driver addresses.
- On Linux, wait for library and DISPLAY checks to succeed. Open the configured display, query the GLX extension, close any opened connection and report the session independently of context and pixel evidence.
- The editor invokes preflight only when entering the workspace. Activate the new window and inspect its current context before font setup. Shut down the window on activation or inspection failure. Project-only commands and startup checks return before this path.
- Check current renderer, API level and required legacy entry points separately. Only the dedicated macOS probe creates a private accelerated legacy CGL context, and it restores the previous one before returning. Read a known RGBA8 texel using the existing render target pool.

## Limitations

The standalone status check creates no window or context. A successful preflight cannot prove presentation, input or driver stability. No driver mutation or dependency redistribution is part of this check. The diagnostic samples entry points and does not validate every transitive library.
