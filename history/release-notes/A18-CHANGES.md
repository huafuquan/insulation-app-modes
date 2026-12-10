# appmode18

Version 0.1.43.3+appmode18. Baseline: delivered appmode17 source archive.

Only UI.m, package version and current UI contract tests change; all other addon sources are byte-identical to appmode17. No proposed secondary-page background redesign is included.

Entry battery uses battery.100.fill (SF Symbols 2 / iOS 14), checked for nil with battery.100 fallback and a drawn template battery final fallback. Both entry labels and glyphs use secondaryLabelColor. Vendor arm64 applyIndex: unselected glyph path 0x94a4->0x94a8 secondaryLabelColor->0x94f8 setTintColor:, title path 0x9594->0x959c secondaryLabelColor->0x95e4 setTextColor:. This is semantic native gray, not sampled RGB.

A single child surface owns the entry background, border, icon and text; the UIButton's own background is clear and internal glyph/title hidden. The shared keyed 0.90 feedback animates that complete surface. Navigation waits for 0.35s rebound; pending rapid taps coalesce, Reduce Motion dispatches immediately without scale, window removal or rotation/size change invalidates pending dispatch. Only the existing unified helper generates haptic feedback. Layout/model transforms remain identity.

Remove the A17 recursive saturated-color conversion, native CPU applyIndex recoloring hook, root layout recoloring hook, root view tint write and shared navigationBar tint write. These touched all native card descendants on layout/return and caused the screen/system icons to turn orange. No guessed color restoration is added. Native CPU and screen/system colors are now owned entirely by the original plugin; orange remains assigned only to custom controls/pages.

Tests: update only A17 assertions superseded by these fixes (invalid battery symbol, broad native recoloring, old internal feedback target). Add A18 source contract and generation/pending model tests for fallback, gray provenance, full-surface ownership, delayed dispatch/cleanup and round-trip mutation scope. These are static/model checks, not UIKit runtime or real-device visual tests. Historical frozen UI suites are retained unchanged and their full-discovery failures are reported separately.

No device installation/respring. iOS 16.2 symbol rendering, actual feel/timing, accessibility changes during animation, portrait/landscape appearance and repeated real-device navigation still require acceptance testing. Mac signed compilation does not prove jailbreak loading/trust registration.
