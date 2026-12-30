# Root headless source checkpoint (Wang 1.0.11)

This is a source checkpoint for the root `src/main.wang` software-rendering CLI, not a BlackEngine 0.5.0 release. The package version remains `0.4.14-preview.1`. The root selects the actual released Spine2D v1.1.0 tag and an official v3 lock to commit `fbeee70e64f100e0ebd3ac1917fb471a1c5a6bc0`. The separate `editor` and `tests` package dependency graphs and full desktop export inventory have not been migrated by this checkpoint.

Official Wang 1.0.11 Mac ARM64 (`CWANG=0`, compiler SHA-256 `da1e03b7ec26f5a51114ba8cb23aaad987791f16a361fcdc2c4cd2a0422f9f9b`) verified strict ownership (zero diagnostics, 42 modules, 866 functions), exact lock unchanged after normal `wang get`, and native build. Source and native version/64×48 dry-run output matched exactly; invalid width was refused; tiny software render PNG bytes matched SHA-256 `46cf80e9302139a53752589e81819ab6fcd481f17623176139bb2b1fa7e7aa7c` (12,419 bytes). Preview native witness digest `6bb46768061be664c9101dba5b2ccc38503e61b9e6f6cbb1c9028f5548657f87`. No GPU, editor, mobile, Linux or Windows native qualification is claimed here.

Additional private migration diagnostics: the existing DisplayProfile and RenderDensity test leaves were adapted to canonical aliases and checked as local test graphs; Source/native 7/7 each, WBC RenderDensity 1/1 passed, DisplayProfile 6/6 failed before execution due to a mandatory module array initializer not lowerable. That genuine WBC failure remains an explicit corrective task, not a pass or skipped case. Full mixed `tests/wang.toml` graph remains separate.

The next actual 0.5.0 candidate will separately bind the qualified compiler/target, final clean source and executable, package checksum and native smoke receipts. Do not relabel this preview witness or substitute the old full runtime locks.

Development-only EAC correction: a private scalar packed table replaces the mandatory global array after independent 128-lane equivalence review. The three adapted local test leaves and a manual standard Linux x64 qualification workflow are now present; actual results are pending. This is not the final 0.5.0 source or package qualification.
