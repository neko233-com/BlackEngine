## Decisions

`DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` selects Xcode's Metal toolchain without changing global `xcode-select`, so MSL compilation is reproducible on this macOS host. Vulkan SPIR-V validation uses Homebrew `glslang` and `vulkan-tools`. DXC was built from Microsoft DirectXShaderCompiler v1.8.2407 source on arm64 macOS with CMake patches for CMake 4 policy and modern libc++.

Simulator acceptance compiles the production Swift BEM3 decoder for `arm64-apple-ios18.0-simulator` and executes it via `xcrun simctl spawn booted`, and compiles the Windows shared C++ BEM3 decoder for `aarch64-linux-android23` and executes it on running `emulator-5554` via `adb`. Both reuse host shader fixtures; they validate loader/runtime semantics, not WeChat native graphics bridges.

## Risks / Trade-offs

Local arm64 DXC build crashes on `Texture2D.Load` DXIL emission, leaving 1 of 3 HLSL kernels unverified in DXIL though syntactically valid HLSL 6. WeChat DevTools CLI requires an interactive login session (`cli islogin` cannot attach to port 9420), so automated WeChat simulator preview remains user-dependent.
