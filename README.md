# Insulation appmode9

Independent `io.github.huafuquan.insulation-appmodes` version `0.1.43.3+appmode9`, requires original `com.doimty.insulation (= 0.1.43.3)` and RootHide mobilesubstrate/PreferenceLoader. Only two addon dylibs and two precise filters; original package untouched. No maintainer scripts or diagnostics.

## Rules and default

The home CPU card is the only default editor. The a8 native InsulationCardCell inheritance, manual `insSelectMode:` interception, `homeCPUMode` separation and appmode6 Observer state migration are retained. Automatic rules never write the saved default. The four original switches are untouched.

“温控自定义” is the master switch for app, battery and lock rules. Off ignores all rules and restores saved home CPU default without deleting any selections. Disabled fresh install does not capture or change the global.

Priority assumption (explicit default pending user confirmation): master off restores default; otherwise enabled connected charging-restore skips all rules and uses current saved home default > configured lock-screen mode > low battery <= nonzero threshold with selected mode > high battery >= nonzero threshold with selected mode > existing visible-app arbitration > saved home CPU default. On lock or unknown lock state app overrides do not run. With no selected lock mode, battery may still apply. An expired rule re-evaluates the next priority rather than editing the default. Modes `off`, `lowPower`, `fullPower` are all explicit selections; absence is disabled, not `off`.

UIDevice battery monitoring and level/state notifications reuse the existing main-queue coalesced evaluator and bounded 2-second fallback. Unknown/NaN/out-of-range level never triggers battery. Each threshold is a persisted integer 0..100; 0 disables, high 100 requires full charge; low 100 matches every known level. Compare normalized floats using exact >=, not rounded percentages. High and low thresholds/modes persist independently; overlapping conditions prefer low battery, as the footer explains. No thresholds are silently changed. Existing GlobalPolicy fresh merge, readback, runtime notification, puppet/restart, latest-only dedup and backoff remain unchanged.

## UI

“按电量设置” is to the right of “按应用设置”. Battery page uses the same inset-grouped background/cells, 12pt vertical padding, semantic dark/light colors, original three icon factories, 148pt mode group, 8pt button gaps and selected pink state as the app page. The first row is “充电解除限制”, a switch restoring home CPU default only when UIDevice batteryState is Charging or Full (connected), not based on 100% level and not a forced performance mode. Unknown/unplugged does not bypass rules; unplugging re-evaluates normal rules. This switch is master-gated and fresh-merge saved independently. Then three single horizontal rows: “锁屏自动开启” “电量高于/等于（N%）开启” and “电量低于/等于（N%）开启”, each with three mode buttons. Re-tap selected mode to disable that rule. Tap battery text to open numeric-keypad threshold editor; explicit Save validates ASCII integer 0..100 before fresh-merge persistence; Cancel/invalid input preserves old value. Titles shrink on narrow widths while buttons retain >=44pt targets. Native UI rendering/portrait-landscape acceptance still requires a device.

Application icon eligibility, per-app cell appearance, selection cancellation and scene arbitration are unchanged. Only requested app-page addition: fourth parallel “全不选” bulk button, compact fitting fonts for four controls. Clear uses fresh-merge `removeAllObjects` over the entire saved app map, including search-hidden and stale app IDs, not just current list. Battery/lock/default/master/unknown keys remain. It remains available even when app enumeration is empty/loading. Success feedback explicitly says enabled battery/lock rules remain effective. Persistence failure uses existing error handling and keeps old visible selection. Clearing app overrides does not secretly disable battery rules.

## Verification

Run `python3 -m unittest discover -s tests -v`; `test_policy.py` also executes 96 app/default combinations. Source/model tests cover thresholds 0..100, exact equality, just-below, unknown, priority, cancellation, fallback, master-off restore/config retention, Charging/Full/Unknown/Unplugged and unplug/default-change transitions and clear-all isolation. a8 app region digest is retained after reversing a narrowly allowlisted clear-button patch in `tests/app_ui_a9_changes.json`; native card/default and full GlobalPolicy execution-chain digests remain checked.

Local genuine Apple LLVM compiles and links arm64+arm64e; cloud macOS Apple clang builds and codesign verifies both slices. Cloud Ubuntu packages independent deb/source/checksum evidence. Static signatures, models and builds do not prove on-device loading or visual equivalence. No installation or respring is performed automatically.

Manual device acceptance: verify both entries and three compact single-line rules portrait/landscape/light/dark; lock mode select/cancel; threshold save invalid/0/100/equal/below; unlock and battery fallbacks; master-off default restore and retained choices; four parallel app bulk controls, clear while search active, and battery continuing after app clear; default unchanged after all automatic transitions.

## Charging is policy-only

The latest user requirement supersedes the earlier automatic-switch interpretation: charging never writes or masks `customCPUEnabled`, and the home master switch continues to show the user's saved setting. Charging restore is only a priority branch when master is on. Master off -> plug -> unplug remains off with every rule preserved. With master on and charging restore selected, Charging/Full applies the latest saved home default; unplugging re-evaluates normal rules without changing the switch. Unknown state is not connected; unknown level does not block an explicitly known Charging/Full state. No pause flag, restore-intent mechanism, UI timer or automatic master enable/disable implementation remains.
