# a36 — immutable snapshots and bounded existing observers

Baseline: appmode35 local source, protocol 31. No companion package, repository feed, device connection, install, attach, respring or native thermal chain replacement.

## Changes
- Migrated valid UnifiedStore reads parse one immutable snapshot, with zero writer locks or atomic writes. Corrupt final files remain protected. Missing/legacy stores still migrate under the stable Preferences directory lock; old files and unknown fields survive.
- Real mutations fresh-read/merge/atomic-write/readback inside that same existing flock protocol. Equal dictionaries return success without write or config notification. Explicit manual actions still mint a new UUID revision every time.
- Observer default/manual/battery/LPM decisions share one evaluation snapshot. A delayed 350ms submit fresh-checks manual intent (including revision) and home mode before arbitration and the existing fresh native merge; changed inputs cancel the stale decision and request evaluation. Default-state mutations also revalidate their original state/intent/home inside the writer transaction.
- CallKit delegate and initial retrieval remain. The 2-second fallback refreshes calls only when enabled valid callMode actually needs it; newly enabling a rule resets known state and requests refresh. Unknown means no connected-call override; connected non-ended/held calls retain original semantics.
- Scene enumeration is skipped only when there is no valid application override. Otherwise existing visibility/ABI/completeness gates and split-screen highest-performance arbitration remain unchanged. Timer remains two seconds, not slowed.
- Loader installation requests are pending-coalesced and complete-gated; Observer/Visual/UI start is idempotent. No new production logging or cache-consistency framework.

## Frozen behavior
Entry process whitelist, original ManualCC chain, Settings two-way interaction binding, battery thresholds, FPS and original native writer body are unchanged. LPM OR/falling edge/manual ownership, charging and Full priority, lockscreen exemption, color/chart native guards remain covered by exact-production-body host tests; chart getter/guard unchanged.

## Verification
GitHub macos-15 executes real Foundation and exact production store/coordinator/evaluation bodies, then actual Apple clang arm64e cross-compilation, strip and strict ad-hoc codesign verification. A35 and a36 identical evaluation inputs produce 229 identical outputs (transports mocked). Host tests are NOT iOS device lifecycle/CallKit/scene IPC measurements.

Instrumented Foundation boundary counts, same 1000 migrated reads:
- a35: 3000 file reads, 1000 atomic writes, 1000 exclusive locks, zero direct read notifications.
- a36: 1000 file reads, zero atomic writes/replacements/exclusive locks/notifications.
- a36 equal config update: success, 1 read, 0 writes/notifications (writer lock retained).
- a36 real config update: 2 reads, 1 atomic write, 1 config notification.
Independent UI/Observer/ARC role processes preserve 300 disjoint fields and unknown keys; exact d79 old store concurrent with a36 preserves 200 disjoint fields and bidirectional intent revisions. This verifies the shared protocol, not a real installed Helper UI. D80 is not rebuilt or required.

Steady per-evaluation call-graph counts, same migrated/default-valid setup as a35 report (not syscall/CPU claims): disabled 19 reads/6 writes -> 2 reads/0 writes; enabled non-default 20/6 -> 4/0; enabled default 32/10 -> 4/0. Extra fresh delayed intent validation is intentionally retained for both enabled targets. Counts exclude actual mutation, initialization, failures, contention and notifications.

No CPU percentage or physical flash/energy estimate is claimed. No real-device acceptance has occurred. Native global plist and unified intent remain two files; unrelated native non-cooperating writers are not made transactional by this change. Old Helper reads still incur the old Helper's own store writes; this package optimizes Insulation's implementation only.

## Publication and artifacts
Only huafuquan/insulation-app-modes was changed from private to public after all 246 reachable historical blobs were credential-pattern scanned and file paths reviewed; no pattern findings. Pattern scans are not proof against every possible secret. Existing vendor package history retained following this project's prior cloud-build convention; vendor binaries are never in the new deb. No other repository visibility changed.
Workflow: .github/workflows/build.yml, appmode36 branch. Artifacts include deb, complete source archive, source byte manifest, raw USTAR audit, strict-signature/dependency/ABI audit and signed dylib. Historical obsolete snapshot discovery is retained as non-gating evidence; explicit current native tests are the release gate.
