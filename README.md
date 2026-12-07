# Insulation application modes

Add-on project for the user-provided Insulation package, retaining its original functionality and package layout. Target package version: `0.1.43.3+appmode1`.

## Status

Build infrastructure is prepared. Runtime.mm and Observer.mm must be reviewed and integrated before manually dispatching the workflow. There is deliberately no push-triggered build and no automatic dispatch.

## Original binary provenance and rights

Vendor input: `vendor/com.doimty.insulation_0.1.43.3_iphoneos-arm64e.deb`, supplied by the requesting user, who authorized modification and publication for this project.

Original Debian metadata credits **be-huge & doimty** as Author and **doimty** as Maintainer. Those fields, package identifier, dependencies, conflicts, replacement/provides fields, maintainer scripts, unmodified binaries and resources are retained. No upstream source license or redistribution grant has been verified. This repository does not claim that the upstream authors granted an open-source license; no license is assigned to their binaries. User authorization is not a representation of upstream licensing rights.

Vendor SHA256: `0f91cecc05b7d80e9e7ac6bf50f0cbba05d81640d4b3400c3ff58bda02922a29`.

## Build

Manually dispatch `.github/workflows/build.yml` after all source files are complete:

1. Ubuntu uses `dpkg-deb` to extract the original tree, original permissions, symlink `/usr/bin/ins -> insulationctl` and control scripts, transporting the tree as tar.
2. `macos-15` uses Apple clang, targets arm64 and arm64e independently, then Apple lipo makes genuine fat dylibs. SDK is sparsely checked out from `theos/sdks` commit `0222fd5413cf4b9af096f37b4621afa2688572f7`, directory `iPhoneOS16.5.sdk` (actual SDK metadata expected 16.4). No Theos toolchain is used.
3. Original preference executable gains `@loader_path/InsulationCustomCPUUI.dylib`; original `insulation.dylib` gains `@loader_path/InsulationAppModeRuntime.dylib`. Original dependency paths, including roothide paths, are not rewritten. Observer is separately injected into SpringBoard using its own filter plist. Mach-O patching fails closed if header padding is insufficient. Changed binaries are ad-hoc signed with Apple codesign, and signatures verified. This is not App Store/developer signing.
4. Verification checks all original architectures and dependencies, original untouched bytes, file modes and symlinks, and the two real addon architecture subtypes. Linux repackages with `dpkg-deb --root-owner-group`; only version and Installed-Size change in control metadata.

Download `insulation-appmode1-deb-source-verification`: `.deb`, `git archive` source archive (including unchanged vendor), `SHA256SUMS`, build/verification/package logs. Logs and diagnostic notes never enter the deb. macOS logs are uploaded even on build failure. No SSH/device access is performed by this workflow.

## Integration checklist

- Add reviewed Runtime.mm and Observer.mm plus any explicitly required source headers; update public allowlist when adding files.
- Runtime must compile as an addon without Theos or injected Substrate link dependencies; original symbols/hooks may be dynamically resolved.
- Observer filter assumes SpringBoard; review implementation against that process before dispatch.
- Confirm protocol compatibility with `SharedState.h` and settings header, UI schema, preference and roothide mapping.
- Review compilation framework and linker needs for completed Objective-C++ sources.
- The workflow has not yet been run; actual Apple SDK compatibility, patch header space and codesign behavior remain to be validated by the first complete-source build.
- Thermal management changes can affect device temperature, stability and battery. Test conservatively and provide a reliable disable/uninstall path.

Public content is explicitly allowlisted: addon source/headers, build tools, this README, workflow, vendor deb and its checksum. No device logs, SSH addresses, credentials, historical working files or local compiler outputs are published.
