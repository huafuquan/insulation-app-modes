# Insulation appmode8

Independent `io.github.huafuquan.insulation-appmodes` version `0.1.43.3+appmode8`, for original `com.doimty.insulation (= 0.1.43.3)`, RootHide mobilesubstrate and PreferenceLoader. Original package is unchanged. Includes only Preferences UI and SpringBoard Observer dylibs plus precise loader filters.

## Home CPU is the default

The original home CPU three-mode card is the only default editor. Its real `RootListController insSelectMode:` method (original arm64 IMP 0x4900; NSString mode argument validated with original mode values) is intercepted only in Preferences. Original save/notification code executes first. A successful custom preference merge then stores the explicit user's mode as `homeCPUMode`. `insCurrentMode` presents that separately persisted default, not the temporary app override. No Control Center interception or general plist-change inference is added.

Observer continues to own `com.doimty.insulation-appmode6-state.plist`: keeping this filename is intentional upgrade migration, not an obsolete state channel. Existing saved default is preserved, never replaced by the currently active temporary global. A home CPU user choice supersedes saved default. Fresh enable captures the original valid global before automatic writes. Disabled fresh install does not capture or change global. The former standalone default selector and explicit `defaultMode` request in custom preferences are no longer read; old saved Observer state remains authoritative until a home CPU choice.

Configured visible app overrides default; exit, home, lock, disabled or unconfigured app restores saved default. Split-screen ordering remains fullPower > off > lowPower. Automatic writes cannot update `homeCPUMode`. Original global fresh-merge, validation/readback, runtime-state notification, puppet/restart chain, latest-only coalescing and failure backoff remain unchanged apart from removing temporary numeric publishing calls. No extra process mutation or daemon is added.

## UI

All four original regions inherit InsulationCardCell and each has a separate PSGroupCell. a7 instead nested that table cell inside another PSTableCell and shared mode-group. a8 removes that entire nesting path. A runtime subclass INCustomCPUCardCell directly inherits the loaded original InsulationCardCell; its methods are supplied by a stateless PSTableCell donor using associated-object storage, never copied ivars or super calls. Original initWithStyle:reuseIdentifier:specifier:, clearSystemBackground, applyGlass, layoutSubviews, refresh and trait callbacks are inherited without override. The original initializer dynamically invokes setupContent after creating card; original layout calls layoutCardContent: on self. The inherited base layoutCardContent: is intentionally a no-op; Auto Layout positions the two rows within the original card. No duplicate cell, background, shadow or outer inset is added. The original layout owns (2,5,width-4,height-10) shadow geometry, glass/card sizing and width feedback.

The entry has its own versioned group and specifier ID (appmode8). One heading, the existing enable switch and “按应用设置” remain. Row height remains 132 with one set of internal content padding. Original source behavior outside this first-level entry is frozen. Static/synthetic tests and cloud compilation do not establish on-device visual acceptance or pixel equality. Screenshot OCR was available; the image-analysis endpoint rejected authentication, so no visual model conclusion is claimed.

The a6 secondary interface code is unchanged except the application eligibility data gate. Fonts, buttons, icons, layout, search, selection, bulk actions and adaptive colors are preserved byte-for-byte by a normalized-region regression hash.

## Application eligibility

Interpretation: apps eligible for a Home Screen launch icon, including folders/App Library; not just icons physically placed on the first page. Gate uses real LSApplicationProxy isLaunchProhibited/isPlaceholder/isInstalled and bundleURL (Theos public headers), then readable `.app` Info.plist with APPL/executable and SpringBoard metadata `SBAppTags` hidden and `SBApplicationLaunchProhibited`. Background-only, agent, WatchKit and extension bundles are excluded. No name blacklist, com.apple-prefix, signature, installation source or container exclusion. Hidden TrollStore apps with hidden metadata are excluded too.

This is metadata-based Home Screen eligibility, NOT a live SpringBoard icon-model enumeration. It does not prove exact equality with the device's currently displayed icon list, including runtime-only restrictions/hiding not represented in readable metadata. No unsupported selector is invented; absence of readable required bundle metadata excludes that item. Metadata fixtures are synthetic, not extracted device service records. No claim that a particular photographed service has a verified internal property. On-device icon-list equality still requires user verification.

## Removed items

Physically removed `addon/DiagnosticState.h`, numeric notify-state publisher/reader/report, all publishing calls in Observer/GlobalPolicy, copy button/action, clipboard export, `tools/DIAGNOSTICS.md`, build required-source references and workflow copy entry. Previous package-external archives are not touched. Required load errors, app-list status/errors, save alerts, global validation/readback, notify return checking and retry/backoff are retained as functional behavior.

## Tests and acceptance

Run `python3 -m unittest discover -s tests -v`. Tests cover initializer recursion, policy/restore cases, frozen global commit chain, frozen secondary UI region, no temporary channels, one home heading, native-card composition, manual default separation/migration, and synthetic desktop-eligibility fixtures. Source/model tests do not execute UIKit or private iOS APIs.

CI runs Ubuntu tests/extraction, macOS Apple clang genuine arm64+arm64e build and codesign verification, then Ubuntu deb packaging. Downloaded artifacts must be independently checked for SHA256, exact four-file payload, filters, architectures, no original collision, no maintainer scripts, source archive equality with public allowlist/commit and run SHA. Cloud build/signature checks are not a8 on-device acceptance. The user's a6 switching confirmation is retained as the verified baseline, not presented as a8 testing.

Manual acceptance: confirm only one home custom heading and native glass alignment in portrait/landscape and light/dark; choose CPU default, select per-app override, enter/exit/lock/disable and verify restore; restart with active override and verify old saved default migration; compare eligible icon apps with Home Screen, checking normal system/user/TrollStore/jailbreak and intentionally hidden apps. No additional test-information button is installed.
