# Insulation Helper 0.1.44

Formal release based on a39 commit 274e404d16260c8904456c5cab5f079290d98027.
Target: iPhone15,3, iOS16.2, RootHide, thin arm64e only. Package ID remains hua.insulationhelper. Requires original com.doimty.insulation package.

All a39 runtime features and orientation branches are retained. Only the existing Helper settings group gains a version footer. No battery reset or diagnostic feature, configuration, resource, daemon or dependency is added. No safe runtime dead-code deletion was established; this release normalizes versioning, delivery naming and production checks, not measured CPU optimization.

Run bash tools/build-macos.sh on authorized macOS. Exact production regression gates are mandatory; historical discovery remains evidence, not an all-tests-pass claim. Apple clang, strip and ad-hoc strict codesign checks do not prove real-device loading or appearance. Locked WiFi event delivery/permissions and portrait/landscape device acceptance remain unverified. CPU reduction has not been measured. No installation, respring, or source-repository publication is performed by the build.

Runtime deb contains exactly InsulationHelper.dylib and its process filter. Tests, history, research, vendor reference and reports stay outside runtime payload. Previous archives remain unchanged.
