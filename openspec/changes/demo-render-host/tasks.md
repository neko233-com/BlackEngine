## 1. Standalone demo updates

- [x] 1.1 Check both source entries using strict Wang and run VM and native tests.
- [x] 1.2 Produce macOS AOT frames and visually inspect baseline and new shots from the same scenes.
- [x] 1.3 Document commands, API migration, evidence and validation limits.

## Evidence

Run the PowerShell commands in the two sibling READMEs from each demo root. Strict VM and native tests passed 8/8 in BlackEngine-Demo2D and 11/11 in BlackEngine-Demo3D on macOS. AOT runs reported stable compact frame hashes, with 2D score 158 and 3D score 1. Compare the mid and dusk PNGs in Demo2D build/shots and Demo3D build/proof. Windows, Linux, GPU, devices and packaging remain unverified.
