# Generic visible-scene gating: qualification boundary

The Observer automatically selects the original complete off/lowPower/fullPower modes, not CPU-only parameters. It does not create scenes or change scene foreground state, and is not tied to one third-party hosting plugin.

It runs in SpringBoard and uses FBSceneManager scene enumeration. Supplied system headers and SDK stubs identify the fixed AXFrontBoardUtils image path used to load the visibility category if missing. The retained framework handle is never unloaded. Loading system framework initializers is not literally side-effect free, but the code does not activate VoiceOver or modify accessibility settings.

The chosen bundle getter chain is FBScene.clientProcess.bundleIdentifier, supported by supplied FrontBoard declarations and guarded at runtime. Scene IDs are not parsed. Enumeration's second block parameter is deliberately never accessed; the observer bounds its own processing to 128 records without assuming it can stop the underlying enumerator.

Only valid application scenes on the main display, foreground-visible and not occluded, qualify. Explicit system/nonapplication scenes are excluded before completeness checks. Unknown candidate visibility or bundle mapping releases the entire override rather than silently omitting a potentially higher-mode app. Lock, disabled, known-empty and error states follow the original global mode. Unconfigured visible apps participate using the global mode; no custom-configured visible app means follow. Global missing/invalid mode defaults to off.

Mode ordering: fullPower > off > lowPower. A two-second timer and lock/configuration hints publish a timestamped mode. Runtime independently rejects future, reserved-bit and expired (12-second) states, and restores the original global mode. Foreground switching is sampled, not guaranteed immediate. Busy main threads can delay heartbeat; TTL then releases the override.

No target-device installation or functional test has been performed. SDK/header evidence establishes API candidates, not exact visibility semantics for every third-party plugin. Complete occlusion, minimized/floating content, switcher snapshots, Control Center and hosted scenes still need device qualification. There is no universal third-party compatibility claim and no speculative Screen-specific fallback.

The separate VisibleSceneDiagnostic source is not compiled or included in this package. This compatibility note and all logs remain outside the deb.
