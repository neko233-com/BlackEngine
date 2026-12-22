## 1. Desktop
- [x] 1.1 Validate selectors, pins, paths, mirror policy and batch bounds before fetching. Offer WangFetch independently through `-WithDownloader` and `be plugin`. Keep the existing `wang get` path separate.
- [x] 1.2 Exercise a local smart HTTP fixture with no Git on the consumer PATH. Reject a wrong commit, HTTP 503 and an interrupted transfer. Preserve a previous valid installation.
- [x] 1.3 Check offline reuse, damaged local sources, deduplication and VM/native consumption of the two fixture packages.
- [x] 1.4 Stage and recheck the macOS Full tree. Run the installed CLI with an empty consumer PATH and verify the tree is unchanged.
- [x] 1.5 Record an HTTPS fetch of a pinned public dependency. Document transfer limits, package selection, opt-in distribution, upgrade and rollback in [the downloader guide](../../../docs/plugin-downloader.md).

## 2. Evidence

Apple M4, bounded local tests. Git served the loopback fixtures. It was unavailable to the download client.

| Check | Observed result |
| --- | --- |
| `pwsh -NoProfile -File ./tools/test-plugin-downloader.ps1` | 3 entries, 2 unique, peak 2. 4 cold requests in 787 ms. 0 additional requests on reuse in 481 ms and offline verification. HTTP 503 and curl_18 rejected. After restoring development tools the consumer reported `two-packages-46` in VM and native modes. |
| `pwsh -NoProfile -File ./tools/test-desktop-ready.ps1` | Temporary Full stage, 122 files, 8 prebuilt apps. The installed CLI handled 3 entries as 2 unique requests in parallel, peak 2. First batch 1335 ms, reuse 615 ms, no warm requests. No system installation. |
| GitHub HTTPS, `neko233-com/wang-gui` tag `v0.4.0`, commit `d5f037eefcd5cc2ed35bdf85750c167936e8bda3` | 15024380 bytes in the shallow PACK. The resulting package contains 10 files totaling 196286 bytes. Tests and other repository files can travel in the PACK but are excluded from the installed source view. |

Windows and Linux native downloads, public mirrors and machine-wide installation remain unverified. A local receipt check does not authenticate a publisher.
