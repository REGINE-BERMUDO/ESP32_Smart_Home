# Verification evidence — December 13, 2026

Project: ESP32 Smart Home. Review branch: `docs/lab-verification-readme`.

The tested firmware and web source match baseline commit `1536320` (implementation integrated from `df71770` through merge `326a654`). This update changes documentation, verification tooling, and ignore rules; it does not change production firmware or web behavior. Exact tested source hashes are listed in `source-hashes.json`.

## Reproducible checks

From the repository root:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools/verify.ps1 -Mode All
```

The runner stops on compile, test, syntax-check, or reviewed static-gate failure. Temporary executables are outside the repository by default. Host tests use assertions; do not pass `NDEBUG`.

| Evidence | Meaning |
| --- | --- |
| [unit-testing.txt](unit-testing.txt) | Actual Node test output: 24 tests passed |
| [native-testing.txt](native-testing.txt) | Actual compilation and execution of HTTP stream, LDR, and report-worker programs: all passed |
| [static-analysis.txt](static-analysis.txt) | Raw Cppcheck 2.16.0 style-inclusive diagnostics; exits nonzero with four linker-symbol pointer reports and one const-array suggestion |
| [static-analysis-reviewed.txt](static-analysis-reviewed.txt) | Warning/performance/portability gate passes for three production sources with documented exact-line linker-symbol exclusions |
| [reproducibility.txt](reproducibility.txt) | Actual execution of the committed verification runner, including `node --check` |
| [platformio-check.txt](platformio-check.txt) | Actual `pio check -d GatewayNode --skip-packages`: exit 0/PASSED with 4 high and 6 low findings; not a clean report |
| `*-build.txt` | December build attempts. Gateway succeeded, the Relay log is incomplete, and the Sensor run stopped when the disk filled |
| `*-build-disk-full.txt` | Retained failed first attempt: Windows ran out of storage; not a source-code pass/fail claim |
| `*-clean.txt` | Generated PlatformIO build output removed between retry builds to keep storage bounded |

The text files preserve the check output from December 13. The [December 16 evidence](../2026-12-16/README.md) contains the actual terminal screenshots for the updated PlatformIO configuration.

## Static-analysis interpretation

Scope: `GatewayNode/src/app_web.cpp`, `SensorNode/src/ldr.c`, and `RelayNode/src/state_reporter.cpp`, using host test interface declarations. This is not whole-firmware/SDK analysis.

| Finding | Interpretation / disposition |
| --- | --- |
| `subtractPointers` at app_web.cpp lines 29, 36, 43, 49 | ESP-IDF provides embedded binary start/end symbols for one linked asset range. Cppcheck models the declarations as separate objects. Only those exact locations are excluded in the reviewed run; the runner checks that the expected asset-length expressions remain at those lines. Raw output is retained. |
| `constVariable` at app_web.cpp line 179 | Optional const route-table advice; not a warning/performance/portability gate failure. Retained rather than bundling unrelated firmware edits. |
| GNU `asm` aliases | Elided for host parser compatibility with `-Dasm(x)=`. |
| Missing system headers | `missingIncludeSystem` notices suppressed; this does not establish that all SDK paths were analyzed. |
| PlatformIO `comparePointers` (4 high) | Same embedded-asset linker start/end expressions, reported under a different diagnostic ID by the PlatformIO-bundled analyzer. |
| PlatformIO `unusedFunction` (5 low) | `getRelayReportedState`, `setupGatewayMesh`, `sendRelayCommand`, `setupWeb`, `setupWiFi` have actual calls in other translation units, verified by source search. No code removed to satisfy incomplete call-graph analysis. |

PlatformIO's check command returned PASSED by its default invocation policy even with high findings. The raw record is not relabeled as zero-defect. The separate, explicitly scoped reviewed gate is the warning/performance/portability check that exits on unsuppressed defects.

Historical hardware observations remain dated October 2026 in the README. These software checks do not establish radio delivery, physical contact state, stack high-water marks, Wokwi functionality, or full compliance with the different multisensor assignment in Laboratory Activity 1.pdf. The scope map is [README_REQUIREMENTS.md](../../README_REQUIREMENTS.md).

No firmware was uploaded and no provisioning data was erased during this update. Credentials, editor state, build binaries, and obsolete worktree templates are excluded from the publication.
