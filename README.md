# Insulation application modes — independent add-on

Package: `io.github.huafuquan.insulation-appmodes`, version `0.1.43.3+appmode4`, RootHide (`iphoneos-arm64e`). Requires the **unmodified original** `com.doimty.insulation (= 0.1.43.3)` and the bootstrap's compatible `mobilesubstrate` loader / PreferenceLoader.

`appmode4` retains the settings-card recursive-initialization and first-load entry fixes, reuses the original card surface and excludes internal services using application metadata (not an Apple/name blacklist). It adds bounded Runtime/Observer diagnostics and checks all five required AX selectors before deciding whether to load their provider. The actual on-device reason automatic mode switching did not take effect is **not established or claimed fixed**. Original mode policy remains: select the complete original off / lowPower / fullPower mode, not CPU-only. Temporary runtime choices remain in memory; unknown scene capability falls back to the global mode.

## appmode4 repair candidate

Runtime uses a private serial queue rather than the daemon main queue. Image/IMP readiness retries once per second without a 60-attempt permanent timeout; binary validation remains fail-closed. Apply notification failures do not commit deduplication state.

The app list and bulk selectors instantiate the original `InsulationModeCardCell`, including its `InsModeTile` glyphs, fonts, glass, shadow, selected thumb and width/trait-aware layout. Only their instance targets are replaced: original tileTapped: is never called and global settings are not written. The list uses the original `InsulationBackdropView`. The custom entry embeds original `InsulationCardCell`; its custom switch/navigation layout and temporary diagnostic button remain addon-owned. Original mode/four-switch cards remain untouched. There is no UIKit device renderer in the build environment, so portrait/landscape and light/dark appearance remain pending on-device visual qualification.

## Temporary diagnostic boundary

See [appmode4 diagnostics](tools/DIAGNOSTICS-APPMODE4.md). Settings → custom mode card → Copy diagnostic information copies a fixed numeric cross-process snapshot and shows confirmation. No Filza script, privileged log reading, device identity, app inventory, credentials or private bootstrap paths are needed. Missing/stale process responses are explicitly unknown; successful notification sending is NOT execution confirmation. State is advisory and unauthenticated, never an input to policy/security. Remove temporary diagnostics after the root cause is confirmed and device qualification completes; the guide includes package-external cleanup.

## Independent loading

Only three addon dylibs and their precise loader plists are installed under `Library/MobileSubstrate/DynamicLibraries` in the RootHide package tree:

- UI: Preferences (`com.apple.Preferences`); waits for the original preferences bundle classes before installing hooks.
- Runtime: `thermalmonitord`; waits for and validates the original binary UUID/code and original dictionary hook before chaining.
- Observer: `SpringBoard`; capability-checked visible-application monitoring.

**No original binary, preference bundle, executable, script or resource is copied into the addon deb. No original installed path is replaced, patched or re-signed.** RootHide loader trust registration and actual injection require device-side verification; cloud checks do not prove them.

## Upgrade / removal

If an earlier integrated `com.doimty.insulation` appmode1 package is installed, first restore/reinstall the unmodified original `0.1.43.3` package through the package manager. Do not keep its patched binaries alongside this standalone addon. Then install this add-on using the package manager so dependencies are enforced. This is not an in-place replacement of the original package. Removing the add-on removes only its six files and leaves the original package installed; preferences are not deleted. No automated device access or install is performed here.

## Cloud build and checks

Manually dispatch `.github/workflows/build.yml`. Ubuntu verifies the pinned vendor checksum and runs policy tests. macOS Apple clang compiles genuine arm64 and arm64e slices using the pinned SDK commit `0222fd5413cf4b9af096f37b4621afa2688572f7`; lipo combines and codesign ad-hoc signs the addon dylibs. Verification checks architecture, signatures, precise filters and absence of original-path collisions. Ubuntu packages the addon only, with no maintainer scripts.

Artifact `insulation-appmode4-deb-source-verification` contains the deb, exact-commit source archive, checksums and build/verification logs. Vendor is a fixed compatibility-test input in the repository/source archive only, never a payload of the addon deb. Build artifacts expire according to GitHub retention settings.

## Provenance and limitations

The user supplied and authorized use/publication of `vendor/com.doimty.insulation_0.1.43.3_iphoneos-arm64e.deb`; its SHA256 is `0f91cecc05b7d80e9e7ac6bf50f0cbba05d81640d4b3400c3ff58bda02922a29`. Original authors are **be-huge & doimty**, maintainer **doimty**. No upstream redistribution grant or open-source license has been verified; no license is assigned to their binaries and user authorization does not establish upstream rights.

Cloud/static verification is **not on-device validation**. UI entry, injection, trust, scene handling, immediate disable and restoration still need conservative device testing. Thermal settings can affect temperature, stability and battery. Public sources exclude crash logs, device identifiers, credentials and personal device paths.
