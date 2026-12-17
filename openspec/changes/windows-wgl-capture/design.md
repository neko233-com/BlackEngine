## Decisions
Attach a window subclass for the WGL context lifetime, independent of gameplay window data. Preserve default handling of nonclient area, children and window lifecycle. Validate request bounds and caller DC before a synchronous GL_FRONT read and bottom-up BGRA DIB transfer. Preserve pixel state and decline unsupported requests. Use the unchanged Editor dual-window tests on disposable projects.

On the tested Windows system, PrintWindow with PW_CLIENTONLY and PW_RENDERFULLCONTENT triggers redirected WM_PAINT, not necessarily WM_PRINTCLIENT. A child attached via SetParent can receive a queued full-region paint instead of a sent one. Accept sent WM_PAINT and full-client child invalidation; never invalidate on SwapBuffers, pass a foreign process DC directly, or read the desktop.
