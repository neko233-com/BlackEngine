## Implementation
- [x] 1.1 Validate settings and render both post passes
- [x] 1.2 Integrate frame replay and verify native output

## Evidence
- 809 tests per backend (interpreter and native). Post configuration: absent, 6 valid, 118 rejected.
- Windows WGL and D3D12 × 2D and 3D: 12 builds, identical default/off captures; 8 enabled frames compared to the CPU reference, max RGB error 1/255. See `build/post-volume/8084b17df844457ea8ff16e19ce64511` and `build/post-volume/bf5af4fe20b2484fad806d77b3185534`.
- Frame replay captured from the native player by the Editor's `tests/perf_ui.ps1 -PostCancel`. No mobile or mini-game claim.
