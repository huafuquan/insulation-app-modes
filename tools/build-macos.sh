#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p out/dylibs out/logs
exec > >(tee out/logs/build.log) 2>&1
for f in UI.m CustomCPUPreferences.h SharedState.h Runtime.mm Observer.mm; do
  test -s "addon/$f" || { echo "Missing required source: addon/$f"; exit 1; }
done
SDK_COMMIT=0222fd5413cf4b9af096f37b4621afa2688572f7
if [ ! -d .sdk/.git ]; then
 git clone --filter=blob:none --no-checkout https://github.com/theos/sdks.git .sdk
fi
git -C .sdk sparse-checkout set iPhoneOS16.5.sdk
git -C .sdk checkout "$SDK_COMMIT"
SDK="$PWD/.sdk/iPhoneOS16.5.sdk"
test -f "$SDK/SDKSettings.plist"
echo "SDK directory is named 16.5; SDK metadata is authoritative (expected 16.4)."
plutil -p "$SDK/SDKSettings.plist"
xcrun clang --version
for spec in 'UI.m:InsulationCustomCPUUI' 'Runtime.mm:InsulationAppModeRuntime' 'Observer.mm:InsulationAppModeObserver'; do
 src=${spec%%:*}; name=${spec#*:}
 for arch in arm64 arm64e; do
  extra=(); driver=clang; frameworks=(-framework Foundation -lobjc)
  if [[ "$src" == *.mm ]]; then driver=clang++; extra=(-std=c++17); fi
  if [[ "$src" == UI.m ]]; then frameworks+=(-framework UIKit -framework QuartzCore -framework CoreGraphics -F"$SDK/System/Library/PrivateFrameworks" -framework Preferences); fi
  if [[ "$src" == Observer.mm ]]; then frameworks+=(-framework UIKit); fi
  xcrun "$driver" -target "$arch-apple-ios14.0" -isysroot "$SDK" -fobjc-arc -fblocks -O2 -Wall -Wextra \
   ${extra[@]+"${extra[@]}"} -dynamiclib "addon/$src" -o "out/dylibs/$name.$arch.dylib" \
   -install_name "@loader_path/$name.dylib" -Wl,-headerpad,0x1000 \
   "${frameworks[@]}"
 done
 xcrun lipo -create "out/dylibs/$name.arm64.dylib" "out/dylibs/$name.arm64e.dylib" -output "out/dylibs/$name.dylib"
 codesign --force --sign - --timestamp=none "out/dylibs/$name.dylib"
 xcrun lipo "out/dylibs/$name.dylib" -verify_arch arm64 arm64e
 codesign --verify --strict --verbose=2 "out/dylibs/$name.dylib"
done
# Extract with dpkg-deb on Linux first; that job carries the original tree across as tar.
tar -xf input/package-tree.tar
cp out/tests.log out/logs/tests.log
PREF=stage/Library/PreferenceBundles/InsulationPrefs.bundle/InsulationPrefs
CORE=stage/Library/MobileSubstrate/DynamicLibraries/insulation.dylib
python3 tools/add_load.py "$PREF" "$PREF.patched" --dylib @loader_path/InsulationCustomCPUUI.dylib > out/logs/patch-prefs.json
python3 tools/add_load.py "$CORE" "$CORE.patched" --dylib @loader_path/InsulationAppModeRuntime.dylib > out/logs/patch-runtime.json
for bin in "$PREF" "$CORE"; do
 mv "$bin.patched" "$bin"
 codesign --force --sign - --timestamp=none "$bin"
 codesign --verify --strict --verbose=2 "$bin"
done
cp out/dylibs/InsulationCustomCPUUI.dylib stage/Library/PreferenceBundles/InsulationPrefs.bundle/
cp out/dylibs/InsulationAppModeRuntime.dylib out/dylibs/InsulationAppModeObserver.dylib stage/Library/MobileSubstrate/DynamicLibraries/
python3 - <<'PY'
import plistlib
from pathlib import Path
p=Path('stage/Library/MobileSubstrate/DynamicLibraries/InsulationAppModeObserver.plist')
p.write_bytes(plistlib.dumps({'Filter':{'Executables':['SpringBoard']}}))
PY
# codesign recognizes the preference main executable as a bundle and seals resources.
# Reseal after adding the UI dylib, not before; otherwise it is an unsealed new resource.
codesign --force --sign - --timestamp=none stage/Library/PreferenceBundles/InsulationPrefs.bundle
python3 tools/verify.py
# tar preserves extracted modes and symlinks; never upload the tree as loose files.
tar -cf out/package-tree-signed.tar stage
