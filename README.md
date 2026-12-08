# Insulation appmode20

Based on the delivered appmode19 Mac source archive. Target: iPhone15,3, iOS16.2, RootHide; arm64e only, not generic arm64. Two home entry buttons have no scale animation: single haptic and immediate navigation. Their dynamic background reproduces the vendor unselected CPU tile color; symbols are calibrated by actual visible alpha height, independently, rather than equal point size. Other button feedback, original secondary backdrops, CPU policies, Observer and helper protocol remain unchanged.

Build on the authorized Mac with `bash tools/build-macos.sh` (SDK and DM paths may be overridden). The build runs current tests, preserves historical discovery output, compiles arm64e with the a19 target ABI, strips local symbols only, ad-hoc signs, verifies, and packages. No cloud, device installation or respring is performed. All historical tests remain intact; current_a20_suite.py selects unchanged historical assertions, while test_a20.py supersedes obsolete entry visual expectations. Static and Mac-host tests do not prove real-device trust registration or visual appearance.

The main package reduction is removal of the arm64 slice plus local symbol stripping; runtime source is slightly larger, not 30% smaller. See A20-CHANGES.md and delivery audit for exact evidence and metrics.
