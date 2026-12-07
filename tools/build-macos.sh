#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p out/dylibs out/logs
exec > >(tee out/logs/build.log) 2>&1
for f in UI.m CustomCPUPreferences.h GlobalPolicy.h Observer.mm; do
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
python3 tests/test_manual_native.py
python3 tests/test_battery_native.py 2>&1 | tee out/logs/battery-native.log
for spec in 'UI.m:InsulationCustomCPUUI' 'Observer.mm:InsulationAppModeObserver'; do
 src=${spec%%:*}; name=${spec#*:}
 for arch in arm64 arm64e; do
  extra=(); driver=clang; frameworks=(-framework Foundation -lobjc)
  if [[ "$src" == *.mm ]]; then driver=clang++; extra=(-std=c++17); fi
  if [[ "$src" == UI.m ]]; then frameworks+=(-framework UIKit -framework QuartzCore -framework CoreGraphics -F"$SDK/System/Library/PrivateFrameworks" -framework Preferences); fi
  if [[ "$src" == Observer.mm ]]; then frameworks+=(-framework UIKit -framework CallKit); fi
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
tar -xf input/package-tree.tar
cp out/tests.log out/logs/tests.log
python3 tools/package.py
python3 tools/verify.py
tar -cf out/package-tree-signed.tar stage
