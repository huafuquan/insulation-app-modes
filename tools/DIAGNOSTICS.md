# appmode5 a2-baseline candidate diagnostics

Settings → original Insulation panel → 复制诊断信息. Clipboard-only numeric snapshots, no log files or Filza steps. Missing/stale Runtime or Observer response is unknown. installed=1 and advancing hook gates are useful evidence, not hardware-state proof. Read README.md for once-only bootstrap loading limits; no automatic daemon kill is included.

# Build and verification logs (outside addon deb)

- `logs/build.log`: Apple clang / SDK metadata, compiler and linker diagnostics, ad-hoc signing checks.
- `logs/tests.log`: shared protocol, policy and UI lifecycle regressions.
- `logs/verify.json`: standalone addon CPU subtype and dependency checks.
- `logs/macho.txt`: lipo, otool and codesign checks for the three addon binaries.
- `package.log`, `contents.log`, `control.log`: dpkg construction, payload and metadata.
- `COMMIT.txt`: exact source commit; `SHA256SUMS`: delivered file hashes.

There are no original-binary patch operations. Original vendor is compatibility-test input only, not an addon payload. No device logs or identifiers are collected. No device access is performed. Cloud compilation, signatures and static verification do not prove device trust, injection, UI or runtime behavior.
