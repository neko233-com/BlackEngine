## 1. Baseline

- [x] 1.1 Inspect existing zlib, PNG and byte-copy implementations.
- [x] 1.2 Measure two textures in bounded local native runs and compare RGBA checksums without copying artwork into the repository.

## 2. Candidate

- [x] 2.1 Exercise overlapping periods at SIMD boundaries and verify declared lengths and corrupted checksums.
- [x] 2.2 Keep a measured single change and verify strict ownership, VM and native on affected paths.
- [x] 2.3 Record local timing evidence and unmeasured boundaries in [verification.md](verification.md).
