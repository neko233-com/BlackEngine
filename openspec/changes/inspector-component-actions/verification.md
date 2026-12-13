# Inspector component verification (Windows x64)

Evidence directories below are under Editor build/ on this workstation. These are interaction, artifact and runtime checks, not additive test counts.

## Editor
- component-suite-611d2e4c62f54a75a852242ca0bdc796: 346 interpreter and the same 346 native tests, zero skips/unsupported. Includes 13 component value and 4 menu tests.
- debug-check-fe11eea2cce64078b66ee0504095a787: inspector-search, multiselect, parent_ui, active_ui, empty_ui, hierarchy_context, row_edit_ui, snapping_ui, toolbar_groups and verify-authoring passed serially.
- component-ui-b0444e0560bb4851913e30c8d121ee06: dedicated HWND input, capture and second-process reopen. Exercised mixed RGB, local parent conversion, wrong-type paste, independent object clipboard, folds, Chinese / English filtering, one-step history, protected unrelated data, rejected group, stale poll and stale dispatch. Scene ROI: 292929 before → 8ca9ff after transform → ffa065 after color paste and on reopen.
- component-ui-e1883b47ef3f4e1ca67317844c3d0e86: repeated UI test after adding Shift+F10, Menu key and invalid input cases. Both runs saved the same assets/main.scene SHA256 5C069B4ABE6F1281081CAFFB31DEF999EE0EF632E72AF05FBF7C1B0DE3AB8886.
- component-release-bd7be53f869b4a5f92f80d6d290712b1: build, MSI cabinet, native rebuild and opt-in project toolbar probe passed. Editor 0.1.0 MSI SHA256 5894E648F0DE3FE4AEAC688EB4E4303E6EE4C5C0A6668C27A1A3172EC376E6DE. Did not install over the user's running Editor.

## Player evidence
Run `pwsh -NoProfile -File tests/component_ui.ps1 -Players`, then `node tests/component_web.mjs <printed-directory>` (requires Edge and resolvable playwright-core). Installation checks are separate; use a new, never-installed, marker-verified QA identity only. This run used the first HWND directory above.

- players.json: four project exports, explicit main.scene binding checked. Independent flat fixture world.scene cooked to BE2 SHA256 5CFCCBA8BAA35F3AA6DBE2B61B49435A774BE9716E0F0491A63497568B163A43 (21,708 triangles). Matched all four payloads. iOS is a source package, not an Apple build or device run.
- installed-windows.log, windows-verified.json: Windows MSI installed, RTX 5070 Ti hardware D3D12, 21 readbacks, PE resource 303 matched the reference as fifth copy. Temporary player removed.
- mumu/report.json, mumu/mumu.png, mumu/cleanup.log: Android 15 x86_64 MuMu 0, APK installed digest matched, GLES 3.2 reported matching BE2 digest and triangle count, two GPU readbacks. Test package removed. Not a physical phone.
- component-web.json, component-web.png: headless Edge 158, NVIDIA Blackwell non-fallback WebGPU. First 1280×720 draw bound 65,124 vertices. Added readback usage and copied the actual bound vertex and color buffers. Vertex hash matches the reference body. Sample, Receiver and Accent world pivots, heights and RGB passed, including Receiver at [2,2,0] and sampled #FF9C63 pixels. No exported code change.
