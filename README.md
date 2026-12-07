# Insulation appmode7

Independent `io.github.huafuquan.insulation-appmodes` version `0.1.43.3+appmode7`, for original `com.doimty.insulation (= 0.1.43.3)`, RootHide mobilesubstrate and PreferenceLoader. Original package is unchanged. Includes only Preferences UI and SpringBoard Observer dylibs plus precise loader filters.

## Home CPU is the default

The original home CPU three-mode card is the only default editor. Its real `RootListController insSelectMode:` method (original arm64 IMP 0x4900; NSString mode argument validated with original mode values) is intercepted only in Preferences. Original save/notification code executes first. A successful custom preference merge then stores the explicit user's mode as `homeCPUMode`. `insCurrentMode` presents that separately persisted default, not the temporary app override. No Control Center interception or general plist-change inference is added.

Observer continues to own `com.doimty.insulation-appmode6-state.plist`: keeping this filename is intentional upgrade migration, not an obsolete state channel. Existing saved default is preserved, never replaced by the currently active temporary global. A home CPU user choice supersedes saved default. Fresh enable captures the original valid global before automatic writes. Disabled fresh install does not capture or change global. The former standalone default selector and explicit `defaultMode` request in custom preferences are no longer read; old saved Observer state remains authoritative until a home CPU choice.

Configured visible app overrides default; exit, home, lock, disabled or unconfigured app restores saved default. Split-screen ordering remains fullPower > off > lowPower. Automatic writes cannot update `homeCPUMode`. Original global fresh-merge, validation/readback, runtime-state notification, puppet/restart chain, latest-only coalescing and failure backoff remain unchanged apart from removing temporary numeric publishing calls. No extra process mutation or daemon is added.

## UI

All four original regions (`InsulationStatusCell`, `InsulationModeCardCell`, `InsulationTogglesCell`, `InsulationAboutCell`) inherit `InsulationCardCell`. Verified original arm64 methods: initializer 0x6a18, applyGlass 0x7024, layoutSubviews 0x73ec, traitCollectionDidChange 0x7658. The new home entry composes an instance of that exact original class and places its controls in the original `card` view. This reuses native UIVisualEffectView glass (original blur style 6), continuous radius 22, shadow view, background clearing, width/insets and trait-aware layout. No custom border or imitation rounded background is drawn. The native container is resized with the row on rotation; its original appearance callbacks remain intact. The outer PSTableCell initializers retain a one-way, idempotent setup path, avoiding recursive initializer dispatch.

One custom heading only; an empty Preferences specifier name and hidden system labels prevent the duplicate title. Only the enable switch and `自定义设置` remain. There is no independent default button or dialog.

The a6 secondary interface code is unchanged except the application eligibility data gate. Fonts, buttons, icons, layout, search, selection, bulk actions and adaptive colors are preserved byte-for-byte by a normalized-region regression hash.

## Application eligibility

Interpretation: apps eligible for a Home Screen launch icon, including folders/App Library; not just icons physically placed on the first page. Gate uses real LSApplicationProxy isLaunchProhibited/isPlaceholder/isInstalled and bundleURL (Theos public headers), then readable `.app` Info.plist with APPL/executable and SpringBoard metadata `SBAppTags` hidden and `SBApplicationLaunchProhibited`. Background-only, agent, WatchKit and extension bundles are excluded. No name blacklist, com.apple-prefix, signature, installation source or container exclusion. Hidden TrollStore apps with hidden metadata are excluded too.

This is metadata-based Home Screen eligibility, NOT a live SpringBoard icon-model enumeration. It does not prove exact equality with the device's currently displayed icon list, including runtime-only restrictions/hiding not represented in readable metadata. No unsupported selector is invented; absence of readable required bundle metadata excludes that item. Metadata fixtures are synthetic, not extracted device service records. No claim that a particular photographed service has a verified internal property. On-device icon-list equality still requires user verification.

## Removed items

Physically removed `addon/DiagnosticState.h`, numeric notify-state publisher/reader/report, all publishing calls in Observer/GlobalPolicy, copy button/action, clipboard export, `tools/DIAGNOSTICS.md`, build required-source references and workflow copy entry. Previous package-external archives are not touched. Required load errors, app-list status/errors, save alerts, global validation/readback, notify return checking and retry/backoff are retained as functional behavior.

## Tests and acceptance

Run `python3 -m unittest discover -s tests -v`. Tests cover initializer recursion, policy/restore cases, frozen global commit chain, frozen secondary UI region, no temporary channels, one home heading, native-card composition, manual default separation/migration, and synthetic desktop-eligibility fixtures. Source/model tests do not execute UIKit or private iOS APIs.

CI runs Ubuntu tests/extraction, macOS Apple clang genuine arm64+arm64e build and codesign verification, then Ubuntu deb packaging. Downloaded artifacts must be independently checked for SHA256, exact four-file payload, filters, architectures, no original collision, no maintainer scripts, source archive equality with public allowlist/commit and run SHA. Cloud build/signature checks are not a7 on-device acceptance. The user's a6 switching confirmation is retained as the verified baseline, not presented as a7 testing.

Manual acceptance: confirm only one home custom heading and native glass alignment in portrait/landscape and light/dark; choose CPU default, select per-app override, enter/exit/lock/disable and verify restore; restart with active override and verify old saved default migration; compare eligible icon apps with Home Screen, checking normal system/user/TrollStore/jailbreak and intentionally hidden apps. No additional test-information button is installed.
