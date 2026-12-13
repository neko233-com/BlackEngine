# Windows x64 · verification

Editor verify-headless.ps1 -Full: 66 files, 510 passed on each backend, no skipped/unsupported. Engine: 827 per backend; WGL 3D and D3D12 2D preview and DLL builds, snapshot checks. No live gameplay edit, GPU presentation or docking test this pass.

Installation guard snapshot test passed. build/quiet-release-203085bbca66473183f4027397245468: build, WiX package (msi-0fc48eb8a7b64511af1c0dcc42b8ebde), cabinet digest and reproducible editor build. The initial toolbar_package probe opened temporary windows and failed on obsolete coordinates. Offline recheck of its 3840x2054 captures (toolbar-package-4c7b661b17a742c2b6751666e50c964a) found 0, 0 and 2323 green pixels, 25 arrow pixels after registration. Default package test now runs without GUI; verified registration and repro with zero frames.

Local update: zero editor processes before MSI. Verified 98 manifest entries, shortcut, single maximized and responding StudioMain instance PID 56652. Installed native SHA256 5e1c54aeca7425958e1bfb3fd647573fbefb09b524ed217d22ee0ad4b4e143e2. No forced shutdown or user source modification.
