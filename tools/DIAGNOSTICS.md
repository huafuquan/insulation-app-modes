# Build and verification log inventory (outside deb)

- `logs/build.log`: Apple clang toolchain and SDK metadata, compiler/linker diagnostics, ad-hoc signing checks.
- `logs/patch-prefs.json`, `logs/patch-runtime.json`: original/patched Mach-O hash and load-command reports.
- `logs/verify.json`: original versus patched architecture/dependency lists and addon architecture verification.
- `logs/macho.txt`: lipo, otool and codesign verification output.
- `package.log`, `contents.log`, `control.log`: Linux dpkg-deb construction, payload and metadata checks.
- `SHA256SUMS`: checksums for delivered deb, source archive and all delivered logs.

No live device logs or device identifiers are collected. This is a cloud build, not an on-device functional verification. Generic visible-scene gating is capability checked but has not been validated on the target device. The addon selects the complete original off/lowPower/fullPower mode, not a CPU-only reimplementation.
