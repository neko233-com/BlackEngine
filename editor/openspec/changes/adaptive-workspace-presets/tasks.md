## 1. Implementation
- [x] 1.1 Share layout sizing and preset identity between model and workspace.
- [x] 1.2 Document proportions and update regression expectations.

## 2. Headless verification
- [x] 2.1 Run layout units on the interpreter and native backend, static checks and OpenSpec. No GUI.

## Verification

`wang test tests/Layouts.test.wang --strict` and its `--native` variant each passed 14 cases; zero skips, failures or unsupported files. Static `wang check` covered main, layout_ui and duo. The change passed strict OpenSpec validation. No editor or player window was opened; rendered appearance and drag behavior remain unverified for this change.
