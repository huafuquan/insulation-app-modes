# Insulation appmode5 — a2 baseline candidate

Independent addon `io.github.huafuquan.insulation-appmodes`, version `0.1.43.3+appmode5`, requires unmodified `com.doimty.insulation (= 0.1.43.3)`, RootHide-compatible mobilesubstrate and PreferenceLoader. This is an experimental candidate, not device-qualified.

## Scope
Based on delivered appmode2 source archive SHA256 `e890b69cec8cbea570f6492c2948606ef70ceaa50473ee546831bcf07fd10fc9`, commit `c6c25ab057746fd25c9c1e6bda6c8220469206fb`. Preserve a2 UI, initialization recursion protection and full original off/lowPower/fullPower policy. Visible split-screen ranking fullPower > off > lowPower; unsupported visibility falls back to saved global. Saved global mode and original switches are never changed by temporary app policies.

Changes: notify-success-only deduplication (including initial follow-global); defer Runtime initialization onto one owning serial queue independent of daemon main queue; reuse existing 1-second timer to wait for late original image/hook without the old 60-attempt permanent cutoff. Integrity mismatch/competing installation remains terminal. No extra retry timers or a4 file diagnostic system. Settings adds only a Copy Diagnostic button to the a2 card.

Diagnostics use numeric Darwin notify snapshots, no file logs, application inventory, paths, IDs or credentials. Runtime heartbeat/install/attempt/rejection and hook call/caller/path/replacement counters distinguish gates; Observer heartbeat/publication code is reported. Missing/stale response is unknown, not disabled/success. Notify send success is NOT proof of policy execution or hardware state. Temporary diagnostics can be removed after qualification.

## Original CC chain and safe reuse
Original CC writes saved thermalPowerMode, updates runtimeState, then posts executePuppetEvent AND restartThermalMonitor. Original daemon restart callback calls kill(getpid(),SIGTERM). We reuse ONLY executePuppetEvent: original complete apply and applySoon pipeline reads a memory-only preference copy at its pinned original callsite. We do not call anonymous binary functions, change disk global mode or restart per app switch.

## Installation/loading boundary — IMPORTANT
Install/upgrade using the RootHide-compatible package manager with original package already present. Only six payload files (three addon dylibs + three precise filters) are installed; no original binaries are replaced. No maintainer scripts run, and the addon does not automatically kill/restart any process.

Static evidence: original package postinst unconditionally performs `killall thermalmonitord`; original postrm does so on removal/purge. This proves the ORIGINAL package's restart convention, not that a generic kill in a new addon guarantees RootHide trust registration or injection. The supplied package contains no RootHide-specific service command that we can prove safely reloads this addon's dylib. Therefore no automatic reload script is added.

After addon installation, an already-running thermalmonitord cannot be assumed to load the new dylib. A respring alone is not proof of a system-daemon reload. Check Copy Diagnostic: Runtime response must become recent, installed=1 and gates must advance. If Runtime remains unknown, use ONLY the device's documented RootHide/bootstrap-managed userspace restart/re-jailbreak/loading procedure, once, after confirming original daemon tweak injection is supported and a disable/recovery path exists. This build does not certify which UI action or command is appropriate to a particular bootstrap. Do not repeatedly kill the daemon, send original CC restart notifications or change modes to force loading. If the bootstrap does not support injection into thermalmonitord, the addon cannot fix that by settings changes. Device load and policy acceptance remain unverified.

Rollback: remove this independent addon in the same package manager, preserving original package/preferences; if needed complete the bootstrap's documented once-only reload so an already loaded dylib is unloaded. Do not install an older integrated patched original alongside it.

## Build
Manual GitHub Actions: Ubuntu tests and extracts pinned original vendor input; macOS-15 Apple clang compiles genuine arm64 + arm64e, ad-hoc codesign, verifies precise filters and manifest; Ubuntu repacks deb with root ownership. Exact-commit source, SHA256SUMS and logs included. Cloud/static checks do not prove RootHide trust/injection or actual on-device thermal operation. Repository contains only explicit source/test/tool/vendor allowlist; reverse-engineering evidence and device extracts are excluded.
