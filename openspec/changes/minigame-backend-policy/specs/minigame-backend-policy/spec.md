## ADDED Requirements

### Requirement: iOS Metal first with WebGPU fallback

WeChat iOS `auto` SHALL select a native Metal bridge when available and fall back to WebGPU when direct Metal is unavailable, preserving the fallback reason. Explicit `metal` SHALL never downgrade to WebGL2.

#### Scenario: Native bridge absent or present

- **WHEN** WeChat iOS runs with and without a native Metal bridge
- **THEN** selection returns `metal` with `directMetal=true` when present, otherwise `webgpu` with a native-Metal-unavailable fallback reason

### Requirement: Android WebGPU and Douyin WebGPU-only

WeChat Android `auto` SHALL prefer WebGPU. Douyin SHALL accept only WebGPU and reject Metal/WebGL2.

#### Scenario: Platform mismatch

- **WHEN** Android auto selects a backend or Douyin receives `metal`
- **THEN** Android selects `webgpu` when available and Douyin rejects non-WebGPU requests explicitly
