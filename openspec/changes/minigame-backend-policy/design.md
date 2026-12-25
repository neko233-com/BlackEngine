## Decisions

`selectBackend` is a pure function of `{platform, os, requested, capabilities}`. WeChat iOS `auto` tries `metal`, `webgpu`, `webgl2`; explicit `metal` tries `metal` then `webgpu` (no WebGL2 downgrade). WeChat Android `auto` tries `webgpu`, `webgl2`. Douyin accepts only `webgpu`. Missing requested backend produces an explicit reason in `fallbackReason` or throws when no backend is usable.

`probeWeChatHost` reports `metalBridge` only when the host exposes native Metal entry points (`getMetalContext`, `createMetalContext`, `getNativeMetalDevice`); `webgpu` only when host/browser WebGPU is present. `resolveProfile` accepts `metal` for WeChat settings and rejects it for Douyin.

## Risks / Trade-offs

Direct Metal availability depends on WeChat client version, iOS high-performance+ mode and Tuanjie/native bridge exposure; this environment cannot verify a real WeChat iOS Metal device. WebGL2 remains a WeChat `auto` compatibility fallback, not a replacement for Metal or explicit WebGPU.
