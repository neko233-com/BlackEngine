## 1. Delivery
- [x] 1.1 Implement view placements and menu fallback
- [x] 1.2 Document bilingual usage and provide an opt-in project example
- [x] 1.3 Check toolbar tests on both Wang backends and validate OpenSpec
- [ ] 1.4 Check physical 1920x1080 native frames and interaction when window tests are allowed

Headless Windows checks: tests/Toolbar.test.wang (12 interpreter, 12 native on the same inputs, 0 unsupported), tests/view_tools.ps1 (native loader and real project starter; build/view-tools-95ec1f8c6c7f43d6a4ce8dd323a90e43/probe.log), OpenSpec strict. No visible window, click or pixel verification in this run.
