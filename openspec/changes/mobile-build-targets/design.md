## Decisions
Use IDs apk, aab, ios with explicit format controls under Android. Keep last successful folder per format and remember the choice while switching platforms. Do not change desktop Play or invoke builds on navigation. The sibling engine owns atomic export via tools/export-mobile.ps1 -Project ... -Format ... and verifies the resulting package. The Editor offers only development signing on Android and unsigned source on iOS.
## Verification
Use disposable projects only. Exercise the actual editor at Full HD, inspect the artifacts and restore Windows as the selected platform. No install/upload of exported products by the Editor.
