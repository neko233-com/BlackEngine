## Decisions
Use a foreground controller with independent held and sampled edge state, signed axis hysteresis, and local focus/disconnect release. Preserve keyboard/touch and the existing gameplay ABI. Do not mistake D-pad for analog stick state. Probe raw events where possible; distinguish simulated pad tests, generated source inspection, and physical device verification.

## Ownership
Windows: tools/windows. Android: tools/android. Web: web. Root: Apple host and export, docs, common contract and validation.
