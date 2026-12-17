## Why
Native Android and iOS gameplay currently lose post processing applied on desktop and Web.
## What Changes
Use the same bounded be.post/1 at build time and grade the fully composed native scene with a GPU pass. Add mobile export entry points for the desktop Editor.
## Capabilities
### New Capabilities
- `native-mobile-post`: project grading on native mobile players
## Impact
Android APK and AAB, iOS source exports, player CLI and validation. No new VM, runtime download, remote signing or automatic installation.
